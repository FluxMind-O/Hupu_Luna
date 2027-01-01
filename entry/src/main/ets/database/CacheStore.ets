import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/**
 * 接口数据缓存（缓存优先渲染，具备严格容量硬顶与智能 LRU 淘汰，绝不无限扩张）
 *
 * - 存储：Preferences hupluna_cache，key 统一加 cache/ 前缀，信封 {"t":写入时间,"a":最近访问时间,"v":json}
 * - 分级 TTL：bpl_mnode/bpl_anchor 30 天、pscore_subj 7 天、其余默认 72 小时；
 * - 过期真删除：get 命中过期数据立即从 Preferences 删除（不再留尸体）；
 * - 硬顶保护：总字节配额（由全局缓存上限换算）+ 最多 MAX_ENTRIES 条；
 *   写入超限时排除关键锚点按 lastAccess（LRU）批量淘汰至配额的 80%，读取零写盘；
 * - 防抖落盘：连续写入合并为一次 flush()，退后台由 CacheManager 调 flushNow() 立即落盘。
 */
const STORE_NAME: string = 'hupluna_cache';
const KEY_PREFIX: string = 'cache/';
const DEFAULT_TTL_MS: number = 72 * 3600 * 1000;
const SCORE_SUBJ_TTL_MS: number = 7 * 24 * 3600 * 1000;
const LONG_TTL_MS: number = 30 * 24 * 3600 * 1000;
const MAX_ENTRIES: number = 600;
const DEFAULT_MAX_BYTES: number = 30 * 1024 * 1024;

export class CachedPayload {
  json: string = '';
  ageMs: number = 0;
}

class CacheEnvelope {
  t: number = 0;
  a: number = 0;
  v: string = '';
}

class CacheMeta {
  size: number = 0;
  t: number = 0;
  lastAccess: number = 0;
  protectedKey: boolean = false;
}

export class CacheStore {
  private static index: Map<string, CacheMeta> | null = null;
  private static flushTimer: number = -1;

  private static getPrefSync(context: common.Context): preferences.Preferences {
    return preferences.getPreferencesSync(context, { name: STORE_NAME });
  }

  private static ttlOf(key: string): number {
    if (key === 'bpl_anchor' || key.startsWith('bpl_mnode/')) {
      return LONG_TTL_MS;
    }
    if (key.startsWith('pscore_subj_')) {
      return SCORE_SUBJ_TTL_MS;
    }
    return DEFAULT_TTL_MS;
  }

  private static isProtected(key: string): boolean {
    return key === 'bpl_anchor' || key.startsWith('bpl_mnode/');
  }

  /** 内存索引初始化（只记录元信息 size/t/lastAccess，不缓存 json 正文，极省内存） */
  private static ensureIndex(pref: preferences.Preferences): Map<string, CacheMeta> {
    if (CacheStore.index !== null) {
      return CacheStore.index;
    }
    const map: Map<string, CacheMeta> = new Map<string, CacheMeta>();
    try {
      const all: Record<string, Object> = pref.getAllSync() as Record<string, Object>;
      const keys: string[] = Object.keys(all);
      const broken: string[] = [];
      for (const k of keys) {
        if (!k.startsWith(KEY_PREFIX)) {
          continue;
        }
        const raw: Object | undefined = all[k];
        if (typeof raw !== 'string' || raw.length === 0) {
          broken.push(k);
          continue;
        }
        try {
          const env: CacheEnvelope = JSON.parse(raw) as CacheEnvelope;
          if (!env || typeof env.v !== 'string' || env.t <= 0) {
            broken.push(k);
            continue;
          }
          const shortKey: string = k.substring(KEY_PREFIX.length);
          const m: CacheMeta = new CacheMeta();
          m.size = env.v.length * 2;
          m.t = env.t;
          m.lastAccess = env.a > 0 ? env.a : env.t;
          m.protectedKey = CacheStore.isProtected(shortKey);
          map.set(k, m);
        } catch (e) {
          broken.push(k);
        }
      }
      if (broken.length > 0) {
        for (const k of broken) {
          try {
            pref.deleteSync(k);
          } catch (e) {
          }
        }
        pref.flush().catch(() => {});
      }
    } catch (e) {
    }
    CacheStore.index = map;
    return map;
  }

  private static scheduleFlush(pref: preferences.Preferences): void {
    if (CacheStore.flushTimer >= 0) {
      clearTimeout(CacheStore.flushTimer);
    }
    CacheStore.flushTimer = setTimeout(() => {
      CacheStore.flushTimer = -1;
      try {
        pref.flush().catch(() => {});
      } catch (e) {
      }
    }, 600);
  }

  /** 按 LRU 淘汰超出配额的普通缓存（保护 bpl_anchor / bpl_mnode 等极小锚点，仅在极端情况下才动） */
  private static evictIfNeeded(pref: preferences.Preferences, map: Map<string, CacheMeta>,
    maxBytes: number, targetRatio: number = 0.8): void {
    let totalBytes: number = 0;
    let normalCount: number = 0;
    const candidates: string[] = [];
    map.forEach((m: CacheMeta, k: string) => {
      totalBytes += m.size;
      if (!m.protectedKey) {
        normalCount++;
        candidates.push(k);
      }
    });
    const targetBytes: number = Math.floor(maxBytes * targetRatio);
    const targetEntries: number = Math.floor(MAX_ENTRIES * targetRatio);
    if (totalBytes <= targetBytes && normalCount <= targetEntries) {
      return;
    }
    candidates.sort((a: string, b: string): number => {
      const ma: CacheMeta | undefined = map.get(a);
      const mb: CacheMeta | undefined = map.get(b);
      return (ma?.lastAccess ?? 0) - (mb?.lastAccess ?? 0);
    });
    for (const k of candidates) {
      if (totalBytes <= targetBytes && normalCount <= targetEntries) {
        break;
      }
      const m: CacheMeta | undefined = map.get(k);
      if (m === undefined) {
        continue;
      }
      try {
        pref.deleteSync(k);
      } catch (e) {
      }
      totalBytes -= m.size;
      normalCount--;
      map.delete(k);
    }
  }

  /** 写缓存（即时更新内存 + 超限 LRU 淘汰 + 600ms 防抖落盘） */
  static async put(context: common.Context, key: string, json: string): Promise<void> {
    try {
      if (!json || json.length === 0) {
        return;
      }
      const pref: preferences.Preferences = CacheStore.getPrefSync(context);
      const map: Map<string, CacheMeta> = CacheStore.ensureIndex(pref);
      const maxBytes: number = CacheStore.currentMaxBytes();
      const size: number = json.length * 2;
      const fullKey: string = `${KEY_PREFIX}${key}`;
      if (size > maxBytes * 0.5) {
        // 单条异常超大内容不写入，防止撑爆 Preferences
        if (map.has(fullKey)) {
          pref.deleteSync(fullKey);
          map.delete(fullKey);
          CacheStore.scheduleFlush(pref);
        }
        return;
      }
      const now: number = Date.now();
      const env: CacheEnvelope = new CacheEnvelope();
      env.t = now;
      env.a = now;
      env.v = json;
      pref.putSync(fullKey, JSON.stringify(env));
      const m: CacheMeta = new CacheMeta();
      m.size = size;
      m.t = now;
      m.lastAccess = now;
      m.protectedKey = CacheStore.isProtected(key);
      map.set(fullKey, m);
      CacheStore.evictIfNeeded(pref, map, maxBytes, 0.85);
      CacheStore.scheduleFlush(pref);
    } catch (e) {
    }
  }

  /** 读缓存：不存在/已过期（真删除）/损坏返回 null */
  static async get(context: common.Context, key: string): Promise<CachedPayload | null> {
    try {
      const pref: preferences.Preferences = CacheStore.getPrefSync(context);
      const map: Map<string, CacheMeta> = CacheStore.ensureIndex(pref);
      const fullKey: string = `${KEY_PREFIX}${key}`;
      const rawVal: preferences.ValueType = pref.getSync(fullKey, '');
      const s: string = rawVal as string;
      if (!s || s.length === 0) {
        if (map.has(fullKey)) {
          map.delete(fullKey);
        }
        return null;
      }
      const env: CacheEnvelope = JSON.parse(s) as CacheEnvelope;
      if (!env || typeof env.v !== 'string' || env.t <= 0) {
        pref.deleteSync(fullKey);
        map.delete(fullKey);
        CacheStore.scheduleFlush(pref);
        return null;
      }
      const age: number = Date.now() - env.t;
      if (age > CacheStore.ttlOf(key)) {
        pref.deleteSync(fullKey);
        map.delete(fullKey);
        CacheStore.scheduleFlush(pref);
        return null;
      }
      const m: CacheMeta | undefined = map.get(fullKey);
      if (m !== undefined) {
        m.lastAccess = Date.now();
      }
      const p: CachedPayload = new CachedPayload();
      p.json = env.v;
      p.ageMs = age;
      return p;
    } catch (e) {
      return null;
    }
  }

  /** 后台智能清理：物理清除全部过期条目，并在超出预算时按 LRU 清到 80% */
  static async smartClean(context: common.Context, maxBytes: number): Promise<void> {
    try {
      const pref: preferences.Preferences = CacheStore.getPrefSync(context);
      const map: Map<string, CacheMeta> = CacheStore.ensureIndex(pref);
      const now: number = Date.now();
      const toDelete: string[] = [];
      map.forEach((m: CacheMeta, fullKey: string) => {
        if (now - m.t > CacheStore.ttlOf(fullKey.substring(KEY_PREFIX.length))) {
          toDelete.push(fullKey);
        }
      });
      for (const k of toDelete) {
        try {
          pref.deleteSync(k);
        } catch (e) {
        }
        map.delete(k);
      }
      CacheStore.evictIfNeeded(pref, map, maxBytes, 0.8);
      if (CacheStore.flushTimer >= 0) {
        clearTimeout(CacheStore.flushTimer);
        CacheStore.flushTimer = -1;
      }
      await pref.flush();
    } catch (e) {
    }
  }

  /** 立即落盘（退后台或进程即将结束时调用，防防抖窗口内丢缓存） */
  static flushNow(context: common.Context): void {
    try {
      const pref: preferences.Preferences = CacheStore.getPrefSync(context);
      if (CacheStore.flushTimer >= 0) {
        clearTimeout(CacheStore.flushTimer);
        CacheStore.flushTimer = -1;
      }
      pref.flush().catch(() => {});
    } catch (e) {
    }
  }

  private static currentMaxBytes(): number {
    try {
      const v: number | undefined = AppStorage.get<number>('imageCacheMb');
      const mb: number = v !== undefined && v > 0 ? v : 512;
      const raw: number = Math.max(8, Math.min(32, Math.round(mb * 0.06)));
      return raw * 1024 * 1024;
    } catch (e) {
      return DEFAULT_MAX_BYTES;
    }
  }

  /** 清空全部数据缓存（不影响 hupluna_settings 里的登录与偏好设置） */
  static async clear(context: common.Context): Promise<void> {
    try {
      const pref: preferences.Preferences = CacheStore.getPrefSync(context);
      if (CacheStore.flushTimer >= 0) {
        clearTimeout(CacheStore.flushTimer);
        CacheStore.flushTimer = -1;
      }
      await pref.clear();
      await pref.flush();
      CacheStore.index = new Map<string, CacheMeta>();
    } catch (e) {
    }
  }
}
