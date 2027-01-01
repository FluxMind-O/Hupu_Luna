import { common } from '@kit.AbilityKit';
import fs from '@ohos.file.fs';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { AppSettings } from '../common/AppSettings';
import { CacheStore } from './CacheStore';
import { HupuApi } from '../network/HupuApi';

const DOMAIN: number = 0x0000;
const TAG: string = 'CacheManager';
const MB: number = 1024 * 1024;
const SMART_CLEAN_MIN_INTERVAL: number = 5 * 60 * 1000;
const IMAGE_DIR_NAME: string = 'ImageKnife';

class DiskFileInfo {
  name: string = '';
  size: number = 0;
  mtime: number = 0;
}

/**
 * 全软件缓存治理与「智能清理」调度中心（纯后台自动运行，无需界面入口）：
 *
 * 智能清理原则（绝不伤害使用体验）：
 * 1. 普通使用不打扰：未超预算时不动任何图片缓存，让 ImageKnife 原生 LRU 处理；
 * 2. 只在后台时机执行：冷启动首屏稳定后（8s）、App 退后台时（5 分钟节流）、用户调小上限时；
 * 3. 图片目录安全预清理在 ImageKnife 初始化之前完成：先按真实文件 mtime 淘汰最旧文件至配额 80%，
 *    再交给 ImageKnife 扫描建索引——既避免外部删文件造成的计数偏差，也彻底绕开 ImageKnife
 *    重扫超 maxFiles 时删错文件与算错 currentMemory 的缺陷；
 * 4. 接口 JSON 缓存统一走 CacheStore 的 TTL 真删除 + LRU 硬顶；
 * 5. 登录 Cookie、频道与偏好设置（hupluna_settings）绝不在任何清理范围内。
 */
export class CacheManager {
  private static running: boolean = false;
  private static lastCleanAt: number = 0;

  /** 冷启动初始化：先安全收敛图片磁盘目录，再初始化 ImageKnife，最后延迟做数据缓存整理 */
  static async initAtStartup(context: common.Context): Promise<void> {
    try {
      await CacheManager.pruneImageDir(context);
      await AppSettings.applyImageCache(context, AppSettings.imageCacheMb());
      hilog.info(DOMAIN, TAG, 'image cache ready, totalLimit=%{public}dMB', AppSettings.imageCacheMb());
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'image cache init failed');
    }
    setTimeout(() => {
      CacheManager.smartClean(context, false).catch(() => {});
    }, 8000);
  }

  /** 用户在设置页修改缓存上限后调用：立即后台生效（预清理 + 重建索引 + 数据缓存压实） */
  static async onLimitChanged(context: common.Context): Promise<void> {
    try {
      await CacheManager.pruneImageDir(context);
      await AppSettings.applyImageCache(context, AppSettings.imageCacheMb());
    } catch (e) {
    }
    await CacheManager.smartClean(context, true);
  }

  /** App 退到后台：立即落盘防抖的数据缓存、释放临时 HTML 内存缓存，并节流做一次智能清理 */
  static onAppBackground(context: common.Context): void {
    CacheStore.flushNow(context);
    try {
      HupuApi.clearShortHtmlCache();
    } catch (e) {
    }
    CacheManager.smartClean(context, false).catch(() => {});
  }

  /** 智能清理主流程（防重入 + 时间节流） */
  static async smartClean(context: common.Context, force: boolean): Promise<void> {
    const now: number = Date.now();
    if (CacheManager.running) {
      return;
    }
    if (!force && now - CacheManager.lastCleanAt < SMART_CLEAN_MIN_INTERVAL) {
      return;
    }
    CacheManager.running = true;
    CacheManager.lastCleanAt = now;
    try {
      const dataMaxBytes: number = AppSettings.dataBudgetBytes(AppSettings.imageCacheMb());
      await CacheStore.smartClean(context, dataMaxBytes);
      // 若用户是在前台改小上限（force=true），图片目录也在此时温和压到新预算
      if (force) {
        await CacheManager.pruneImageDir(context);
      }
    } catch (e) {
      hilog.warn(DOMAIN, TAG, 'smartClean error: %{public}s', String(e));
    } finally {
      CacheManager.running = false;
    }
  }

  /**
   * 图片磁盘缓存预清理：
   * 仅当真实总字节超图片配额或文件数超上限时才动手，按文件 mtime 由旧到新删至配额的 80%。
   */
  private static async pruneImageDir(context: common.Context): Promise<void> {
    const dir: string = `${context.cacheDir}/${IMAGE_DIR_NAME}`;
    try {
      if (!fs.accessSync(dir)) {
        return;
      }
      const names: string[] = await fs.listFile(dir);
      if (!names || names.length === 0) {
        return;
      }
      const totalMb: number = AppSettings.imageCacheMb();
      const budgetBytes: number = AppSettings.imageBudgetMb(totalMb) * MB;
      const maxFiles: number = AppSettings.imageMaxFiles(totalMb);

      // 分批并发读取文件属性（每批 32 个，避免一次性数千个并发任务占用内存）
      const files: DiskFileInfo[] = [];
      let totalBytes: number = 0;
      for (let i: number = 0; i < names.length; i += 32) {
        const slice: string[] = names.slice(i, i + 32);
        const stats: (fs.Stat | null)[] = await Promise.all(slice.map(async (name: string): Promise<fs.Stat | null> => {
          try {
            return await fs.stat(`${dir}/${name}`);
          } catch (e) {
            return null;
          }
        }));
        for (let j: number = 0; j < stats.length; j++) {
          const st: fs.Stat | null = stats[j];
          if (st !== null && st !== undefined && st.isFile()) {
            const info: DiskFileInfo = new DiskFileInfo();
            info.name = slice[j];
            info.size = st.size;
            info.mtime = st.mtime > 0 ? st.mtime : st.ctime;
            files.push(info);
            totalBytes += info.size;
          }
        }
      }

      const count: number = files.length;
      if (totalBytes <= budgetBytes && count <= maxFiles) {
        // 未超预算：一张图都不删，最大化保留用户浏览习惯
        return;
      }

      files.sort((a: DiskFileInfo, b: DiskFileInfo): number => a.mtime - b.mtime);
      let remainBytes: number = totalBytes;
      let remainCount: number = count;
      const targetBytes: number = Math.floor(budgetBytes * 0.8);
      const targetCount: number = Math.floor(maxFiles * 0.8);
      let removed: number = 0;
      for (const f of files) {
        if (remainBytes <= targetBytes && remainCount <= targetCount) {
          break;
        }
        const fullPath: string = `${dir}/${f.name}`;
        try {
          await fs.unlink(fullPath);
          remainBytes -= f.size;
          remainCount--;
          removed++;
        } catch (e) {
        }
      }
      hilog.info(DOMAIN, TAG, 'pruneImageDir removed=%{public}d beforeBytes=%{public}d remainBytes=%{public}d',
        removed, totalBytes, remainBytes);
    } catch (e) {
    }
  }
}
