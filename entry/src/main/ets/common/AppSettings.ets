/**
 * 应用偏好设置（Preferences 持久化 + AppStorage 全局同步）
 *
 * - 图片磁盘缓存上限：默认 512MB，设置页可自定义
 * - 播放设置：信息流（首页推荐）是否自动播放 / 打开帖子是否自动播放
 *
 * 所有值在 EntryAbility 首帧前同步写入 AppStorage，页面用 @StorageLink 直接读，
 * 无需等异步恢复，避免首帧用默认值导致"开关是关的却先播了一帧"。
 */
import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { ImageKnife } from '@ohos/imageknife';

const STORE_NAME: string = 'hupluna_settings';
const KEY_IMAGE_CACHE_MB: string = 'image_cache_mb';
const KEY_AUTOPLAY_FEED: string = 'autoplay_feed';
const KEY_AUTOPLAY_POST: string = 'autoplay_post';

/** AppStorage 键（页面 @StorageLink 同名读取） */
export class SettingsKey {
  static readonly IMAGE_CACHE_MB: string = 'imageCacheMb';
  static readonly AUTOPLAY_FEED: string = 'autoplayFeed';
  static readonly AUTOPLAY_POST: string = 'autoplayPost';
}

/** 全软件缓存总上限默认/边界（MB），图片与数据缓存共享此预算 */
export const DEFAULT_CACHE_MB: number = 512;
export const MIN_CACHE_MB: number = 128;
export const MAX_CACHE_MB: number = 2048;
/** 常用档位 */
export const CACHE_PRESETS: number[] = [128, 256, 512, 1024];

export class AppSettings {
  private static pref(context: common.Context): preferences.Preferences {
    return preferences.getPreferencesSync(context, { name: STORE_NAME });
  }

  /** 首帧前同步恢复全部设置到 AppStorage（EntryAbility 调用） */
  static restore(context: common.Context): void {
    let cacheMb: number = DEFAULT_CACHE_MB;
    let feed: boolean = true;
    let post: boolean = true;
    try {
      const pref: preferences.Preferences = AppSettings.pref(context);
      cacheMb = AppSettings.clampMb(Number(pref.getSync(KEY_IMAGE_CACHE_MB, DEFAULT_CACHE_MB) as number));
      feed = pref.getSync(KEY_AUTOPLAY_FEED, true) as boolean;
      post = pref.getSync(KEY_AUTOPLAY_POST, true) as boolean;
    } catch (e) {
    }
    AppStorage.setOrCreate<number>(SettingsKey.IMAGE_CACHE_MB, cacheMb);
    AppStorage.setOrCreate<boolean>(SettingsKey.AUTOPLAY_FEED, feed);
    AppStorage.setOrCreate<boolean>(SettingsKey.AUTOPLAY_POST, post);
  }

  /** 读取当前缓存上限（MB） */
  static imageCacheMb(): number {
    const v: number | undefined = AppStorage.get<number>(SettingsKey.IMAGE_CACHE_MB);
    return AppSettings.clampMb(v === undefined ? DEFAULT_CACHE_MB : v);
  }

  /** 缓存上限规整到合法区间（非法值回退默认） */
  static clampMb(v: number): number {
    if (!Number.isFinite(v) || v <= 0) {
      return DEFAULT_CACHE_MB;
    }
    const n: number = Math.floor(v);
    if (n < MIN_CACHE_MB) {
      return MIN_CACHE_MB;
    }
    if (n > MAX_CACHE_MB) {
      return MAX_CACHE_MB;
    }
    return n;
  }

  /** 图片磁盘缓存配额（总预算的 85%，剩余留给接口 JSON 数据缓存） */
  static imageBudgetMb(totalMb: number): number {
    return Math.max(64, Math.round(AppSettings.clampMb(totalMb) * 0.85));
  }

  /** 接口 JSON 数据缓存字节配额（总预算的 6%，限幅 8~32MB） */
  static dataBudgetBytes(totalMb: number): number {
    const rawMb: number = Math.max(8, Math.min(32, Math.round(AppSettings.clampMb(totalMb) * 0.06)));
    return rawMb * 1024 * 1024;
  }

  /**
   * ImageKnife 张数上限放宽（按平均 ~25KB/张估算），保证由「字节容量配额」主导淘汰，
   * 避免大量 10~25KB 缩略图在几十 MB 时就把张数上限顶死。
   */
  static imageMaxFiles(totalMb: number): number {
    return Math.max(6000, AppSettings.imageBudgetMb(totalMb) * 40);
  }

  /**
   * 初始化 ImageKnife 磁盘缓存（预算取图片子配额）。
   * 调用前应通过 CacheManager 完成图片目录预清理，确保重扫时文件数远低于 maxFiles。
   */
  static async applyImageCache(context: common.Context, mb: number): Promise<void> {
    const size: number = AppSettings.clampMb(mb);
    const imgMb: number = AppSettings.imageBudgetMb(size);
    const maxFiles: number = AppSettings.imageMaxFiles(size);
    try {
      await ImageKnife.getInstance().initFileCache(context, maxFiles, imgMb * 1024 * 1024);
    } catch (e) {
    }
  }

  /** 保存缓存上限并同步 AppStorage（磁盘与数据缓存由 CacheManager.onLimitChanged 统一生效） */
  static async setImageCacheMb(context: common.Context, mb: number): Promise<void> {
    const size: number = AppSettings.clampMb(mb);
    AppStorage.setOrCreate<number>(SettingsKey.IMAGE_CACHE_MB, size);
    try {
      const pref: preferences.Preferences = AppSettings.pref(context);
      await pref.put(KEY_IMAGE_CACHE_MB, size);
      await pref.flush();
    } catch (e) {
    }
  }

  /** 信息流自动播放开关 */
  static async setAutoPlayFeed(context: common.Context, on: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>(SettingsKey.AUTOPLAY_FEED, on);
    try {
      const pref: preferences.Preferences = AppSettings.pref(context);
      await pref.put(KEY_AUTOPLAY_FEED, on);
      await pref.flush();
    } catch (e) {
    }
  }

  /** 打开帖子自动播放开关 */
  static async setAutoPlayPost(context: common.Context, on: boolean): Promise<void> {
    AppStorage.setOrCreate<boolean>(SettingsKey.AUTOPLAY_POST, on);
    try {
      const pref: preferences.Preferences = AppSettings.pref(context);
      await pref.put(KEY_AUTOPLAY_POST, on);
      await pref.flush();
    } catch (e) {
    }
  }
}
