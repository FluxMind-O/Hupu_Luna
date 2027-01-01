import { HupuApi } from '../network/HupuApi';
import { NbaApi } from '../network/NbaApi';
import { SoccerApi } from '../network/SoccerApi';
import { LolApi, LolNewsItem, LolNewsPage, LolScheduleData, LolScheduleMatch, LolMatchNavPayload } from '../network/LolApi';
import { ThreadListItem, ThreadListPage, NbaNewsItem, MatchItem, MatchDay, HotRankItem, SoccerMatchItem } from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { FeedSkeleton } from '../views/Skeleton';
import { Spacing, FontSize, Radius, RouteName } from '../common/Theme';
import { thumbUrl } from '../common/Utils';
import { compactCount, formatHeat } from '../views/TagChip';
import { ChannelDef, ChannelKind, ChannelCatalog } from '../common/Channels';
import { OfficialAccounts } from '../common/OfficialAccounts';
import { ChannelStore } from '../database/ChannelStore';
import { CacheStore, CachedPayload } from '../database/CacheStore';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { common } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';

/**
 * 频道缓存键前缀。
 * 版本号用于隔断历史缓存：本次修复了"中国足球/国际足球资讯"频道数据源错配，
 * 旧缓存中残留的错误内容（NBA 资讯）若继续命中会先于网络结果显示。
 */
const HOME_CACHE_PREFIX: string = 'home3_lol/';

/**
 * 常驻视频播放器层（解决推荐流上下滑反复闪烁黑屏）：
 * 1. Video 组件一旦挂载便**永不因暂停/滚动而销毁**，起停全部走 VideoController.start()/pause()：
 *    暂停停留在最后一帧画面，继续播放从原位置无缝续播，绝不重新缓冲黑屏；
 * 2. 首帧真正渲染完成（onStart/onUpdate）之前，封面图始终盖在 Video 之上兜底，**任何时刻都不会露出黑色 Surface**；
 * 3. 处理挂载与状态切换竞态：加载途中被划走时，在 onPrepared/onStart 回调里立即按最新 wantActive 暂停。
 */
@Component
struct FeedVideoLayer {
  @Prop src: string = '';
  @Prop @Watch('onActiveChange') active: boolean = false;
  @Prop @Watch('onMutedChange') muted: boolean = true;
  @Prop heightVp: number = 180;
  @Prop coverUrl: string = '';

  @State videoMounted: boolean = false;
  @State frameReady: boolean = false;
  private controller: VideoController = new VideoController();
  private wantActive: boolean = false;

  aboutToAppear(): void {
    this.syncPlayState();
  }

  aboutToDisappear(): void {
    this.wantActive = false;
    try {
      this.controller.pause();
    } catch (e) {
    }
  }

  onActiveChange(): void {
    this.syncPlayState();
  }

  onMutedChange(): void {
    // muted 属性通过 .muted(this.muted) 绑定实时生效，无需重建播放器
  }

  private syncPlayState(): void {
    if (this.src.length === 0) {
      this.wantActive = false;
      return;
    }
    this.wantActive = this.active;
    if (this.active) {
      if (!this.videoMounted) {
        // 首次起播时挂载 Video（autoPlay(true)），封面盖住直到首帧渲染完成
        this.videoMounted = true;
      } else {
        try {
          this.controller.start();
        } catch (e) {
        }
      }
    } else if (this.videoMounted) {
      // 暂停而非销毁：画面停留在最后一帧，续播不重头开始
      try {
        this.controller.pause();
      } catch (e) {
      }
    }
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      if (this.videoMounted && this.src.length > 0) {
        Video({ src: this.src, controller: this.controller })
          .autoPlay(true)
          .muted(this.muted)
          .loop(true)
          .controls(false)
          .objectFit(ImageFit.Cover)
          .width('100%')
          .height(this.heightVp)
          .onStart(() => {
            // 若回调时已经不希望播放（例如加载期间快速滑走），立刻暂停，防止状态撕裂
            if (!this.wantActive) {
              try {
                this.controller.pause();
              } catch (e) {
              }
              return;
            }
            this.frameReady = true;
          })
          .onUpdate((_e: PlaybackInfo) => {
            if (this.wantActive && !this.frameReady) {
              this.frameReady = true;
            }
          })
          .onPause(() => {
          })
      }

      // 首帧兜底封面：Video 尚未渲染首帧时始终由封面盖住（穿透触摸），彻底消除黑屏闪烁
      if (!this.frameReady && this.coverUrl.length > 0) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: thumbUrl(this.coverUrl, 640),
            objectFit: ImageFit.Cover
          }
        })
          .width('100%')
          .height(this.heightVp)
          .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height(this.heightVp)
    .hitTestBehavior(HitTestMode.None)
  }
}

/** 通用信息流行 */
class FeedRow {
  tid: string = '';
  title: string = '';
  author: string = '';
  userHeader: string = '';
  tag: string = '';
  time: string = '';
  meta: string = '';
  cover: string = '';
  pics: string[] = [];
  isVideo: boolean = false;
  videoDur: string = '';
  /** true = 官方大卡样式（仅推荐频道） */
  officialCard: boolean = false;
  /** 视频直连播放地址（推荐流自动播放用） */
  videoUrl: string = '';
  /** 封面真实宽高（单图/视频区按比例定高） */
  coverW: number = 0;
  coverH: number = 0;
  /** 官方大卡数据栏：回复 / 亮 / 分享 / 浏览（视频为播放量） */
  replies: number = 0;
  lights: number = 0;
  shareNum: number = 0;
  viewNum: number = 0;
  /** 神回复（亮评） */
  lightReplyContent: string = '';
  lightReplyUser: string = '';
  lightReplyCount: number = 0;
}

/** 媒体区尺寸（vp） */
class MediaBox {
  w: number = 0;
  h: number = 0;
}

/** 频道顶部比赛条 */
class StripItem {
  matchId: string = '';
  title: string = '';
  homeName: string = '';
  awayName: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  homeTeamId: string = '';
  awayTeamId: string = '';
  stage: string = '';
  leagueName: string = '';
  league: string = '';
  done: boolean = false;
  /** 比赛进行中（进行中也要允许点进详情看实时评分） */
  live: boolean = false;
  /** 比赛状态原始值（COMPLETED / INPROGRESS / NOTSTARTED） */
  status: string = '';
  /** 状态描述（如"第四节 剩2:20" / "已结束"） */
  statusDesc: string = '';
  timeText: string = '';
  pv: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  scoreCountText: string = '';
  intro: string = '';
}

/** 官方过滤频道的数据包 */
class OfficialFeed {
  rows: FeedRow[] = [];
  seen: Set<string> = new Set<string>();
  fallback: boolean = false;
}

class OfficialPage {
  rows: FeedRow[] = [];
  seen: Set<string> = new Set<string>();
  pageIndex: number = 0;
  dryPages: number = 0;
  hasMore: boolean = true;
}

/** 频道缓存快照（缓存优先渲染：先渲缓存再静默刷新） */
class HomeCacheData {
  rows: FeedRow[] = [];
  ranks: HotRankItem[] = [];
  days: MatchDay[] = [];
  strip: StripItem[] = [];
  cursor: string = '';
  hasMore: boolean = false;
  page: number = 0;
}

@Component
export struct HomePage {
  @Consume('pageStack') pageStack: NavPathStack;
  @StorageLink('channelIdsJson') @Watch('onChannelsChanged') channelIdsJson: string = '';
  @StorageLink('activeChannelId') @Watch('onActiveChanged') activeChannelId: string = '';
  @State channels: ChannelDef[] = [];
  @State rows: FeedRow[] = [];
  @State ranks: HotRankItem[] = [];
  @State days: MatchDay[] = [];
  @State strip: StripItem[] = [];
  @State activeLeague: string = '';
  @State state: LoadState = LoadState.Loading;
  @State refreshing: boolean = false;
  @State staleTip: boolean = false;
  @StorageLink('topAvoidPx') topAvoidPx: number = 0;
  @State hasMore: boolean = false;
  @State activeKind: string = '';
  @State contentAlpha: number = 1;
  @State enterOffsetX: number = 0;
  /** 当前自动播放的视频帖 tid（推荐流；空=无） */
  @State playingTid: string = '';
  /** 各视频行实时可见比例（tid → ratio），用于滚动停止后挑选最优可见视频 */
  private videoRatios: Map<string, number> = new Map<string, number>();
  /** 列表滚动中（滚动期间不切台、不暂停销毁，停止后防抖挑选） */
  private listScrolling: boolean = false;
  /** 滚动停止/可见性变化的防抖定时器（避免滑动途中反复切台闪烁） */
  private idlePickTimer: number = -1;
  /** 首页当前是否对用户可见（进入详情页/切后台时暂停解码，回来后原位续播） */
  @State pageVisible: boolean = true;
  /** 内容区宽度缓存（vp，惰性计算） */
  private cachedContentW: number = 0;
  /** 官方频道已展示的 tid（翻页捞历史时去重，跨请求保持） */
  private officialSeen: Set<string> = new Set<string>();
  /** 官方频道是否已回退到普通帖子流（回退后不再按官方过滤） */
  private officialFallback: boolean = false;
  /** 官方频道连续无收获页数（用于判定官方内容到底） */
  private officialDryPages: number = 0;
  /** 当前视频是否静音（默认静音，切换视频时复位） */
  @State videoMuted: boolean = true;
  /** 设置项：信息流（推荐频道）视频是否自动播放 */
  @StorageLink('autoplayFeed') @Watch('onAutoplayChanged') autoplayFeed: boolean = true;
  /** 静音按钮按下标记：防止点击穿透触发卡片的"打开帖子" */
  private mutePressed: boolean = false;
  /** 手动点播按钮按下标记：自动播放关闭时点播，不触发"打开帖子" */
  private videoTapPressed: boolean = false;
  private pageIndex: number = 0;
  private cursor: string = '';
  private loadingMore: boolean = false;
  private loadSeq: number = 0;
  private channelScroller: Scroller = new Scroller();
  private lastLoadedChannelId: string = '';
  private lastSwitchDir: number = 1;
  private tapThresholdPx: number = 0;
  private swipeThresholdPx: number = 0;
  private itemStartX: number = 0;
  private itemStartY: number = 0;
  private itemMoved: boolean = true;
  private swipeStartX: number = 0;
  private swipeStartY: number = 0;
  private swipeLastX: number = 0;
  private swipeLastY: number = 0;
  /** 内容区滑动手势状态：0=无 1=待判定 2=横向切频道 3=纵向（交列表） */
  private panState: number = 0;
  /** 滑动方向判定阈值（10vp 转 px） */
  private resolvePx: number = 0;
  /** 列表是否处于滚动中（滚动中的抬起不算点击，防误触跳帖） */
  private scrollArmed: boolean = false;
  /** 按下时间戳（点击时长上限判定） */
  private pressStartTs: number = 0;

  aboutToAppear(): void {
    this.initOnce();
  }

  private getCtx(): common.Context {
    // 优先用 EntryAbility 存入的全局上下文（最可靠），失败再取 getHostContext
    try {
      const stored: Object | undefined = AppStorage.get<Object>('appContext');
      if (stored) {
        return stored as common.Context;
      }
    } catch (e) {
    }
    return this.getUIContext().getHostContext() as common.Context;
  }

  private async initOnce(): Promise<void> {
    // 频道列表：EntryAbility 已在首帧前写回 AppStorage；此处兜底处理冷启动读盘失败的情况
    let json: string = this.channelIdsJson;
    if (json.length === 0) {
      let ids: string[] = [];
      try {
        ids = await ChannelStore.load(this.getCtx());
      } catch (e) {
      }
      ids = ChannelCatalog.sanitize(ids);
      if (ids.length === 0) {
        ids = ChannelCatalog.defaults();
      }
      json = JSON.stringify(ids);
      AppStorage.setOrCreate<string>('channelIdsJson', json);
    }
    // 上次停留栏目：EntryAbility 已同步恢复；若仍为空则回落到频道列表首项
    if (this.activeChannelId.length === 0) {
      const ids2: string[] = JSON.parse(json) as string[];
      const target: string = ids2.length > 0 ? ids2[0] : 'recommend';
      // 触发 onActiveChanged -> loadActive
      AppStorage.setOrCreate<string>('activeChannelId', target);
    }
    this.rebuildChannels();
    // 频道栏滚到选中项（恢复的栏目可能不在屏内；延迟等列表完成首次布局）
    const activeIdx: number = this.indexOfChannel(this.activeChannelId);
    if (activeIdx > 0) {
      setTimeout(() => {
        try {
          this.channelScroller.scrollToIndex(activeIdx, false, ScrollAlign.CENTER);
        } catch (e) {
        }
      }, 50);
    }
    if (this.activeChannelId.length > 0) {
      this.loadActive(false);
    }
  }

  /** 栏目切换时持久化，供下次启动恢复（同步写入，防退出前异步未落盘） */
  private saveLastChannel(id: string): void {
    if (id.length === 0) {
      return;
    }
    ChannelStore.saveLast(this.getCtx(), id);
    hilog.info(0x0000, 'HupuLuna', 'saveLastChannel ok: %{public}s', id);
  }

  onChannelsChanged(): void {
    this.rebuildChannels();
  }

  onActiveChanged(): void {
    const isSwitch: boolean =
      this.lastLoadedChannelId.length > 0 && this.lastLoadedChannelId !== this.activeChannelId;
    this.saveLastChannel(this.activeChannelId);
    this.loadActive(isSwitch);
  }

  private rebuildChannels(): void {
    const list: ChannelDef[] = [];
    const json: string = this.channelIdsJson;
    if (json.length > 0) {
      try {
        const ids: string[] = ChannelCatalog.sanitize(JSON.parse(json) as string[]);
        for (const id of ids) {
          list.push(ChannelCatalog.find(id));
        }
      } catch (e) {
      }
    }
    if (list.length === 0) {
      for (const id of ChannelCatalog.defaults()) {
        list.push(ChannelCatalog.find(id));
      }
    }
    this.channels = list;
    let found: boolean = false;
    for (const c of list) {
      if (c.id === this.activeChannelId) {
        found = true;
      }
    }
    if (!found && list.length > 0) {
      AppStorage.setOrCreate<string>('activeChannelId', list[0].id);
    }
  }

  private mapThreads(items: ThreadListItem[], officialCard: boolean): FeedRow[] {
    const result: FeedRow[] = [];
    for (const t of items) {
      result.push(this.mapOne(t, officialCard));
    }
    return result;
  }

  /** 单条映射（loadMore 追加时复用） */
  private mapOne(t: ThreadListItem, officialCard: boolean = false): FeedRow {
    const row: FeedRow = new FeedRow();
    {
      row.tid = t.tid;
      row.title = t.title;
      row.author = t.userName;
      row.tag = t.topicName;
      row.time = t.time;
      // 浏览量有值时补充展示（PC 话题流提供；m 站接口无此字段）
      row.meta = t.visits > 0
        ? `${compactCount(t.visits)} 浏览 · ${compactCount(t.replies)} 回复`
        : `${compactCount(t.replies)} 回复 · ${compactCount(t.recommendCount)} 亮`;
      row.cover = t.coverUrl;
      row.userHeader = t.userHeader;
      for (const u of t.picUrls) {
        row.pics.push(u);
      }
      row.isVideo = t.isVideo;
      row.videoDur = t.videoDuration;
      row.videoUrl = t.videoUrl;
      row.coverW = t.coverWidth;
      row.coverH = t.coverHeight;
      row.replies = t.replies;
      row.lights = t.recommendCount;
      row.shareNum = t.shareNum;
      // 浏览数优先用 visits（官方号发文列表提供），视频帖回退到播放量
      row.viewNum = t.visits > 0 ? t.visits : t.playNum;
      row.lightReplyContent = t.lightReplyContent;
      row.lightReplyUser = t.lightReplyUser;
      row.lightReplyCount = t.lightReplyCount;
      // 关键：官方大卡样式标记（此前漏赋值，导致推荐频道仍走紧凑卡）
      row.officialCard = officialCard;
    }
    return row;
  }

  /** 列表底部文案（官方频道到底时说明原因，避免用户以为内容缺失） */
  private footerText(): string {
    const ch: ChannelDef = ChannelCatalog.find(this.activeChannelId);
    if (!this.hasMore) {
      if (ch.officialSources.length > 0 && !this.officialFallback) {
        return '已无更多官方资讯';
      }
      return '已经到底了';
    }
    return ch.officialSources.length > 0 ? '上拉加载更多官方资讯' : '上拉加载更多';
  }

  /** 内容区宽度（vp）：屏幕宽 - 列表左右内边距，供媒体区按比例定高 */
  private contentWidthVp(): number {
    if (this.cachedContentW > 0) {
      return this.cachedContentW;
    }
    let w: number = 328;
    try {
      const screenW: number = this.getUIContext().px2vp(display.getDefaultDisplaySync().width);
      if (screenW > 0) {
        w = screenW - Spacing.lg * 2;
      }
    } catch (e) {
    }
    this.cachedContentW = w;
    return w;
  }

  /**
   * 媒体区高度：按真实比例计算并限幅（对齐官方卡片尺寸）。
   * 16:9 横屏视频 ≈ 184vp 完整显示；4:3、竖屏内容封顶 200vp（视频侧 Cover 裁切铺满，消除黑边）。
   * 旧实现竖屏视频给到 340vp 且用 Contain，导致面积过大 + 左右黑边。
   */
  private mediaHeight(row: FeedRow): number {
    const minH: number = 150;
    const maxH: number = 200;
    if (row.coverW <= 0 || row.coverH <= 0) {
      return maxH;
    }
    const ratio: number = row.coverW / row.coverH;
    if (ratio <= 0) {
      return maxH;
    }
    const h: number = this.contentWidthVp() / ratio;
    if (h < minH) {
      return minH;
    }
    return h > maxH ? maxH : h;
  }

  /**
   * 单图媒体区尺寸（对齐官方形制）：
   * - 横图（宽高比 ≥ 1.2）：满宽，高度按比例限幅 150~200vp；
   * - 竖图/方图：给"小图"形态（内容宽 42%，高度封顶 200vp），
   *   避免满宽渲染成大横条并裁掉画面主体（官方此类图即为小图展示）。
   */
  private singleBox(row: FeedRow): MediaBox {
    const box: MediaBox = new MediaBox();
    const cw: number = this.contentWidthVp();
    let ratio: number = 1.5;
    if (row.coverW > 0 && row.coverH > 0) {
      ratio = row.coverW / row.coverH;
    }
    if (ratio >= 1.2) {
      let h: number = cw / ratio;
      if (h < 150) {
        h = 150;
      }
      if (h > 200) {
        h = 200;
      }
      box.w = cw;
      box.h = h;
      return box;
    }
    let w: number = cw * 0.42;
    let h: number = w / ratio;
    if (h > 200) {
      h = 200;
      w = h * ratio;
    }
    box.w = w;
    box.h = h;
    return box;
  }

  /** 视频可见比例变化：仅记录实时比例，滚动中不切台；非滚动中走防抖调度 */
  private onVideoAreaChange(tid: string, ratio: number): void {
    if (ratio <= 0.01) {
      this.videoRatios.delete(tid);
    } else {
      this.videoRatios.set(tid, ratio);
    }
    if (!this.listScrolling) {
      this.scheduleIdlePick();
    }
  }

  /** 关闭"信息流自动播放"时立刻停掉正在播的视频（暂停在最后一帧） */
  onAutoplayChanged(): void {
    if (!this.autoplayFeed && this.playingTid.length > 0) {
      this.playingTid = '';
    } else if (this.autoplayFeed) {
      this.scheduleIdlePick();
    }
  }

  /** 手动点播/换台：切换目标时复位静音；续播同一目标不改变用户当前静音设置 */
  private startPlay(tid: string): void {
    if (this.playingTid !== tid) {
      this.videoMuted = true;
      this.playingTid = tid;
    }
  }

  /** 防抖调度：180ms 内连续滚动/可见性抖动合并为一次最优选台 */
  private scheduleIdlePick(): void {
    if (this.idlePickTimer >= 0) {
      clearTimeout(this.idlePickTimer);
      this.idlePickTimer = -1;
    }
    this.idlePickTimer = setTimeout(() => {
      this.idlePickTimer = -1;
      this.applyIdlePick();
    }, 180);
  }

  private applyIdlePick(): void {
    if (this.listScrolling || !this.autoplayFeed || !this.pageVisible) {
      return;
    }
    // 1. 当前播放目标仍清晰可见（≥35%）→ 继续播它不换台（迟滞防抖，杜绝两视频临界反复切换）
    if (this.playingTid.length > 0) {
      const curRatio: number = this.videoRatios.get(this.playingTid) ?? 0;
      if (curRatio >= 0.35) {
        return;
      }
    }
    // 2. 挑选当前可见比例最高且 ≥50% 的视频
    let bestTid: string = '';
    let bestRatio: number = 0.5;
    this.videoRatios.forEach((ratio: number, tid: string) => {
      if (ratio >= bestRatio && tid.length > 0 && (this.videoRatios.get(tid) ?? 0) > 0) {
        bestRatio = ratio;
        bestTid = tid;
      }
    });
    if (bestTid.length > 0) {
      if (bestTid !== this.playingTid) {
        this.videoMuted = true;
        this.playingTid = bestTid;
      }
      return;
    }
    // 3. 无可播候选且原播放目标已几乎不可见（<20%）：暂停在最后一帧（不销毁不闪黑）
    if (this.playingTid.length > 0) {
      const curRatio: number = this.videoRatios.get(this.playingTid) ?? 0;
      if (curRatio < 0.2) {
        this.playingTid = '';
      }
    }
  }

  /** 静音开关触摸：标记按下态，避免点击穿透到卡片触发"打开帖子" */
  private onMuteTouch(e: TouchEvent): void {
    if (e.type === TouchType.Down) {
      this.mutePressed = true;
    } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
      // 延迟清除：父级卡片 Up 判定发生在同一事件派发内，需等其读完标记
      setTimeout(() => {
        this.mutePressed = false;
      }, 0);
    }
  }

  /** 滚动开始：只标记滚动状态，不销毁也不清空正在播的视频（让视频自然播放/跟手移动，杜绝起停黑屏） */
  private onFeedScrollStart(): void {
    this.listScrolling = true;
    if (this.idlePickTimer >= 0) {
      clearTimeout(this.idlePickTimer);
      this.idlePickTimer = -1;
    }
  }

  /** 滚动停止：防抖 180ms 后从当前可见视频帖中挑最优目标播放（当前仍清晰可见则保持不换台） */
  private onFeedScrollStop(): void {
    this.listScrolling = false;
    this.scheduleIdlePick();
  }

  /**
   * 官方资讯行
   * @param tag 来源标签（频道名，如 NBA / 中国篮球 / 国际足球）
   */
  private mapNews(items: NbaNewsItem[], tag: string): FeedRow[] {
    const result: FeedRow[] = [];
    for (const n of items) {
      const row: FeedRow = new FeedRow();
      row.tid = n.tid;
      row.title = n.title;
      row.tag = tag;
      row.time = n.publishTime.length >= 16 ? n.publishTime.substring(5, 16) : n.publishTime;
      row.meta = `${compactCount(n.replies)} 回复 · ${compactCount(n.lights)} 亮`;
      row.cover = n.img;
      result.push(row);
    }
    return result;
  }

  /** LoL 官方资讯流映射（标题去 [流言板] 前缀与冒号后空格，封面直用接口 250w 缩略图） */
  private mapLolNews(items: LolNewsItem[]): FeedRow[] {
    const result: FeedRow[] = [];
    for (const n of items) {
      const row: FeedRow = new FeedRow();
      row.tid = n.tid;
      let t: string = n.title;
      if (t.indexOf('[流言板]') === 0) {
        t = t.substring(5).trim();
      }
      row.title = t.replace(new RegExp('：\\s+', 'g'), '：');
      row.tag = '英雄联盟';
      row.time = n.publishTime.length >= 16 ? n.publishTime.substring(5, 16) : n.publishTime;
      row.meta = `${n.replies} 回复`;
      row.cover = n.img;
      row.isVideo = n.isVideo;
      row.replies = n.replies;
      row.lights = n.lights;
      row.officialCard = false;
      result.push(row);
    }
    return result;
  }

  /** 未开赛/未来在前（升序），往期在后（升序） */
  private orderDays(raw: MatchDay[]): MatchDay[] {
    const now: Date = new Date();
    const y: number = now.getFullYear();
    const mo: number = now.getMonth() + 1;
    const da: number = now.getDate();
    const todayStr: string = `${y}${mo < 10 ? '0' + mo : mo}${da < 10 ? '0' + da : da}`;
    const upcoming: MatchDay[] = [];
    const past: MatchDay[] = [];
    for (const day of raw) {
      if (day.day >= todayStr) {
        upcoming.push(day);
      } else {
        past.push(day);
      }
    }
    const result: MatchDay[] = upcoming;
    for (let i = past.length - 1; i >= 0; i--) {
      result.push(past[i]);
    }
    return result;
  }

  /**
   * 加载当前频道数据
   * @param animate 频道切换场景（保留旧内容、新内容滑入淡入）
   */
  private async loadActive(animate: boolean): Promise<void> {
    const ch: ChannelDef = ChannelCatalog.find(this.activeChannelId);
    this.loadSeq = this.loadSeq + 1;
    const seq: number = this.loadSeq;
    const keepContent: boolean = animate && this.state === LoadState.Ready;
    this.loadingMore = false;
    this.pageIndex = 0;
    this.cursor = '';
    this.hasMore = false;
    // 官方频道状态复位（去重集合 / 回退标记 / 连续无收获计数）
    this.officialSeen = new Set<string>();
    this.officialFallback = false;
    this.officialDryPages = 0;
    // 内容重载：停止在播视频并清空可见比例，避免旧行残留播放
    this.playingTid = '';
    this.videoRatios.clear();
    if (this.idlePickTimer >= 0) {
      clearTimeout(this.idlePickTimer);
      this.idlePickTimer = -1;
    }
    if (!keepContent) {
      this.rows = [];
      this.ranks = [];
      this.days = [];
      this.strip = [];
      this.activeKind = ch.kind;
      this.activeLeague = ch.matchLeague;
      this.staleTip = false;
      // 缓存优先：下拉刷新（refreshing=true）时用户明确要新数据，跳过缓存直取网络
      if (!this.refreshing) {
        await this.renderFromCache(ch.id, seq);
      }
      if (this.state !== LoadState.Ready) {
        this.state = LoadState.Loading;
      }
    }
    try {
      let newRows: FeedRow[] = [];
      let newRanks: HotRankItem[] = [];
      let newDays: MatchDay[] = [];
      let newStrip: StripItem[] = [];
      let newCursor: string = '';
      let newHasMore: boolean = false;
      let newPage: number = 0;
      let newOfficialSeen: Set<string> | null = null;
      let newOfficialFallback: boolean = false;
      // 比赛条与主内容并行请求（旧实现串行等待，白白多耗一个 RTT）
      let stripPromise: Promise<StripItem[]> = Promise.resolve([] as StripItem[]);
      if (ch.matchLeague.length > 0) {
        stripPromise = this.loadStrip(ch.matchLeague, ch.name).catch(() => [] as StripItem[]);
      }
      if (ch.kind === ChannelKind.HOT) {
        newRanks = await HupuApi.getHotRanks();
      } else if (ch.kind === ChannelKind.SCHEDULE) {
        newDays = this.orderDays(await NbaApi.getSchedule());
      } else if (ch.newsSource.length > 0 || ch.kind === ChannelKind.NBA) {
        // 官方资讯流（NBA / 中国篮球 / 国际足球）：替代帖子流，避免个人帖子混入
        // 首屏为资讯页固定 30+ 条；上拉时用 topicId 对应的资讯板块捞官方历史（见 loadMore）
        const src: string = ch.newsSource.length > 0 ? ch.newsSource : 'nba';
        newRows = this.mapNews(await NbaApi.getLeagueNews(src), ch.name);
        newCursor = '';
        newHasMore = ch.officialSources.length > 0 && ch.topicId > 0;
        // 首屏为资讯页，未消耗 PC 话题页，故页码从 0 起（上拉时从第 1 页开始捞）
        newPage = 0;
      } else if (ch.id === 'lol') {
        // 英雄联盟：官方电竞资讯流（带封面/视频标识），顶部 LoL 赛程条由 stripPromise 并行加载
        const lp: LolNewsPage = await LolApi.getNews(1, '');
        newRows = this.mapLolNews(lp.items);
        newCursor = lp.cursor;
        newHasMore = lp.hasMore;
        newPage = 1;
      } else if (ch.kind === ChannelKind.TOPIC && ch.officialSources.length > 0) {
        // 纯官方频道：官方号发文 + PC 话题页第 1 页官方帖过滤
        // 上拉时继续翻 PC 话题页捞官方历史帖（见 loadMore），滑到底才停
        const off: OfficialFeed = await this.fetchOfficialRows(ch);
        newRows = off.rows;
        newOfficialSeen = off.seen;
        newOfficialFallback = off.fallback;
        newCursor = '';
        newHasMore = true;
        newPage = 1;
      } else if (ch.kind === ChannelKind.SEARCH) {
        // 关键词聚合频道（英超/评分/预测/选秀日等）：官方 search2 近期帖子流（带封面图、分页有效）
        const kwText: string = ch.keyword.length > 0 ? ch.keyword : ch.name;
        const rawItems: ThreadListItem[] = await HupuApi.searchThreads(kwText, 1);
        const items: ThreadListItem[] = this.filterSearchItems(rawItems, kwText);
        newRows = this.mapThreads(items, false);
        newCursor = '';
        newHasMore = rawItems.length >= 12;
        newPage = 1;
      } else if (ch.kind === ChannelKind.TOPIC) {
        // 专区/话题频道：PC 站分页流（支持无限滚动）
        const res: ThreadListPage = await HupuApi.getForumThreads(ch.topicId, 1);
        newRows = this.mapThreads(res.items, false);
        newCursor = '';
        newHasMore = res.hasMore;
        newPage = 1;
      } else {
        const res: ThreadListPage = await HupuApi.getWalkingStreet(1, '');
        newRows = this.mapThreads(res.items, true);
        newCursor = res.cursor;
        newHasMore = res.hasMore;
        newPage = 1;
      }
      if (ch.matchLeague.length > 0) {
        try {
          const all: StripItem[] = await stripPromise;
          newStrip = all.length > 4 ? all.slice(0, 4) : all;
        } catch (e) {
          newStrip = [];
        }
      }
      if (seq !== this.loadSeq) {
        return;
      }
      if (newOfficialSeen !== null) {
        this.officialSeen = newOfficialSeen;
        this.officialFallback = newOfficialFallback;
      }
      if (keepContent) {
        // 入场起始态：不可见 + 从切换反方向进入
        this.contentAlpha = 0;
        this.enterOffsetX = this.lastSwitchDir > 0 ? 36 : -36;
      }
      this.rows = newRows;
      this.ranks = newRanks;
      this.days = newDays;
      this.strip = newStrip;
      // 官方频道：把首屏 tid 登记进去重集合，上拉捞历史时不会重复展示
      if (ch.officialSources.length > 0) {
        for (const r of newRows) {
          if (r.tid.length > 0) {
            this.officialSeen.add(r.tid);
          }
        }
      }
      this.activeKind = ch.kind;
      this.activeLeague = ch.matchLeague;
      this.pageIndex = newPage;
      this.cursor = newCursor;
      this.hasMore = newHasMore;
      const empty: boolean = newRows.length === 0 && newRanks.length === 0 && newDays.length === 0;
      this.state = empty ? LoadState.Empty : LoadState.Ready;
      this.lastLoadedChannelId = ch.id;
      this.staleTip = false;
      this.saveChannelCache(ch.id, newRows, newRanks, newDays, newStrip, newCursor, newHasMore, newPage);
      if (keepContent) {
        // 延迟一帧：等起始态渲染后再播入场动画（同一同步块内启动会被吞掉）
        const targetSeq: number = seq;
        setTimeout(() => {
          if (targetSeq !== this.loadSeq) {
            return;
          }
          this.getUIContext().animateTo({ duration: 220, curve: Curve.FastOutSlowIn }, () => {
            this.contentAlpha = 1;
            this.enterOffsetX = 0;
          });
        }, 16);
      } else {
        this.contentAlpha = 1;
        this.enterOffsetX = 0;
      }
    } catch (e) {
      if (seq === this.loadSeq) {
        if (this.state === LoadState.Ready) {
          // 缓存内容已在渲染：保持展示 + 提示"稍早内容"，不显示错误页
          this.staleTip = true;
          this.lastLoadedChannelId = ch.id;
          // keepContent=true 时 contentAlpha 已被设为 0、enterOffsetX 已偏移，
          // 网络失败后必须恢复可见性，否则内容永久透明
          this.contentAlpha = 1;
          this.enterOffsetX = 0;
        } else {
          this.state = LoadState.Error;
          this.contentAlpha = 1;
          this.enterOffsetX = 0;
          this.lastLoadedChannelId = ch.id;
        }
      }
    }
    this.refreshing = false;
  }

  /** 缓存优先：读取频道快照并立即渲染（网络成功后会被静默替换） */
  /** 写频道缓存（fire-and-forget，失败静默） */
  private saveChannelCache(channelId: string, rows: FeedRow[], ranks: HotRankItem[], days: MatchDay[],
    strip: StripItem[], cursor: string, hasMore: boolean, page: number): void {
    const data: HomeCacheData = new HomeCacheData();
    data.rows = rows;
    data.ranks = ranks;
    data.days = days;
    data.strip = strip;
    data.cursor = cursor;
    data.hasMore = hasMore;
    data.page = page;
    CacheStore.put(this.getCtx(), `${HOME_CACHE_PREFIX}${channelId}`, JSON.stringify(data));
  }

  /**
   * 缓存行归一化：旧版本快照缺少新增字段（videoUrl/官方大卡数据等），
   * 直接渲染会取到 undefined.length 崩溃，逐字段兜底。
   */
  private normalizeRows(raw: FeedRow[]): FeedRow[] {
    const result: FeedRow[] = [];
    if (!raw) {
      return result;
    }
    for (const r of raw) {
      const row: FeedRow = new FeedRow();
      row.tid = r.tid ?? '';
      row.title = r.title ?? '';
      row.author = r.author ?? '';
      row.userHeader = r.userHeader ?? '';
      row.tag = r.tag ?? '';
      row.time = r.time ?? '';
      row.meta = r.meta ?? '';
      row.cover = r.cover ?? '';
      row.pics = r.pics ?? [];
      row.isVideo = r.isVideo === true;
      row.videoDur = r.videoDur ?? '';
      row.officialCard = r.officialCard === true;
      // 视频直链带时效 auth_key（数小时过期），缓存快照里的链接多已失效：
      // 缓存阶段不自动播放（封面+时长仍正常显示），网络返回最新链接后再播
      row.videoUrl = '';
      row.coverW = r.coverW ?? 0;
      row.coverH = r.coverH ?? 0;
      row.replies = r.replies ?? 0;
      row.lights = r.lights ?? 0;
      row.shareNum = r.shareNum ?? 0;
      row.viewNum = r.viewNum ?? 0;
      row.lightReplyContent = r.lightReplyContent ?? '';
      row.lightReplyUser = r.lightReplyUser ?? '';
      row.lightReplyCount = r.lightReplyCount ?? 0;
      result.push(row);
    }
    return result;
  }

  private async renderFromCache(channelId: string, seq: number): Promise<void> {
    let cached: CachedPayload | null = null;
    try {
      cached = await CacheStore.get(this.getCtx(), `${HOME_CACHE_PREFIX}${channelId}`);
    } catch (e) {
    }
    if (cached === null || seq !== this.loadSeq) {
      return;
    }
    try {
      const data = JSON.parse(cached.json) as HomeCacheData;
      if (!data) {
        return;
      }
      this.rows = this.normalizeRows(data.rows);
      this.ranks = data.ranks || [];
      this.days = data.days || [];
      this.strip = data.strip || [];
      this.cursor = data.cursor || '';
      this.hasMore = data.hasMore === true;
      this.pageIndex = data.page || 0;
      const empty: boolean = this.rows.length === 0 && this.ranks.length === 0 && this.days.length === 0;
      this.state = empty ? LoadState.Empty : LoadState.Ready;
      this.staleTip = true;
      this.contentAlpha = 1;
      this.enterOffsetX = 0;
    } catch (e) {
      // 缓存损坏：忽略，走正常网络加载
    }
  }

  /**
   * 官方资讯优先：抓取该频道官方号发文 + PC 话题页官方帖过滤。
   *
   * 主源——官方号主页：`getUserPosts` 一次 20 条跨板块发文（快，一次请求），
   *   按 topicId 过滤即得本频道最新官方帖。
   * 补充源——PC 话题页第 1 页：单页约 50 条（是 m 站话题流的 5 倍），
   *   过滤白名单官方号即得更多官方内容。**上拉时继续翻页捞历史**（见 loadMore）。
   *
   * 若两源合计仍少于 FALLBACK_MIN，说明该话题确无稳定官方内容，
   * 回退展示原始帖子流——空频道比混入个人帖更糟。
   */
  private async fetchOfficialRows(ch: ChannelDef): Promise<OfficialFeed> {
    const MIN_SUPPLEMENT: number = 12;
    const FALLBACK_MIN: number = 3;
    const feed: OfficialFeed = new OfficialFeed();
    const merged: ThreadListItem[] = [];
    const seen: Set<string> = new Set<string>();
    feed.seen = seen;

    // 主源：频道配置的官方号发文，按本频道板块过滤
    if (ch.officialSources.length > 0) {
      const puids: string[] = ch.officialSources.split(',');
      for (const raw of puids) {
        const puid: string = raw.trim();
        if (puid.length === 0) {
          continue;
        }
        try {
          const posts: ThreadListItem[] = await HupuApi.getUserPosts(puid);
          for (const it of posts) {
            if (ch.topicId > 0 && it.topicId !== ch.topicId) {
              continue;
            }
            if (it.tid.length === 0 || seen.has(it.tid)) {
              continue;
            }
            seen.add(it.tid);
            merged.push(it);
          }
        } catch (e) {
        }
      }
    }

    // 补充源：PC 话题页第 1 页的官方帖（PC 被风控时降级到 m 站话题流）
    if (merged.length < MIN_SUPPLEMENT) {
      let items: ThreadListItem[] = [];
      try {
        const res: ThreadListPage = await HupuApi.getForumThreads(ch.topicId, 1);
        items = res.items;
      } catch (e) {
        try {
          const res: ThreadListPage = await HupuApi.getTopicThreads(ch.topicId, 1, '');
          items = res.items;
        } catch (e2) {
        }
      }
      for (const it of items) {
        if (!OfficialAccounts.isOfficial(it.userName) || seen.has(it.tid)) {
          continue;
        }
        seen.add(it.tid);
        merged.push(it);
      }
    }

    if (merged.length >= FALLBACK_MIN) {
      feed.rows = this.mapThreads(merged, false);
      return feed;
    }
    // 回退：原始帖子流
    const raw: ThreadListPage = await HupuApi.getTopicThreads(ch.topicId, 1, '');
    feed.rows = this.mapThreads(raw.items, false);
    feed.fallback = true;
    return feed;
  }

  /**
   * 官方频道加载更多：翻 PC 话题页捞官方历史帖（纯官方，绝不混入个人帖）。
   * - 命中官方帖则追加
   * - 连续 DRY_LIMIT 页无官方帖 → 判定官方内容已到底（滑到底就停）
   * - 翻到 MAX_PAGE 或遇 WAF 风控 → 同样停止，不做无限重试
   *
   * 注：PC 话题页按"最后回复时间"排序，官方帖分布不均，故不因单页无收获就停，
   * 需连续多页无收获才判定到底（避免过早截断历史内容）。
   */
  private async loadMoreOfficial(ch: ChannelDef, startPage: number, initialSeen: Set<string>,
    startDryPages: number): Promise<OfficialPage> {
    const MAX_PAGE: number = 30;
    const DRY_LIMIT: number = 2;
    // 单页命中率不均（搜索过滤后可能只有 2~5 条），内部连续翻页攒够 TARGET 条再返回，
    // 避免"上拉一次页面毫无变化"的体验
    const TARGET: number = 6;
    const MAX_ROUNDS: number = 4;
    const result: OfficialPage = new OfficialPage();
    const seen: Set<string> = new Set<string>();
    initialSeen.forEach((tid: string) => {
      seen.add(tid);
    });
    result.seen = seen;
    result.pageIndex = startPage;
    result.dryPages = startDryPages;
    for (let round: number = 0; round < MAX_ROUNDS; round++) {
      if (result.pageIndex >= MAX_PAGE) {
        result.hasMore = false;
        break;
      }
      const page: number = result.pageIndex + 1;
      result.pageIndex = page;
      let items: ThreadListItem[] = [];
      if (ch.historyKeyword.length > 0) {
        // 资讯频道：搜索官方标志词（带图），按 fid 过滤到本频道板块
        try {
          const list: ThreadListItem[] = await HupuApi.searchThreads(ch.historyKeyword, page);
          for (const it of list) {
            if (it.fid === ch.topicId) {
              items.push(it);
            }
          }
        } catch (e) {
          result.hasMore = false;
          break;
        }
      } else {
        // 话题频道：PC 话题页（无图，但纯官方）
        try {
          const res: ThreadListPage = await HupuApi.getForumThreads(ch.topicId, page);
          items = res.items;
        } catch (e) {
          // 风控/网络异常：停止翻页（保留已加载内容），避免持续触发风控
          result.hasMore = false;
          break;
        }
      }
      let hit: number = 0;
      for (const it of items) {
        // 双保险：搜索分支按 fid 过滤 + 官方号白名单；话题分支按白名单过滤
        if (!OfficialAccounts.isOfficial(it.userName) || seen.has(it.tid)) {
          continue;
        }
        seen.add(it.tid);
        result.rows.push(this.mapOne(it));
        hit++;
      }
      result.dryPages = hit > 0 ? 0 : result.dryPages + 1;
      if (result.rows.length >= TARGET || result.dryPages >= DRY_LIMIT) {
        break;
      }
    }
    if (result.dryPages >= DRY_LIMIT) {
      result.hasMore = false;
    }
    return result;
  }

  /** 关键词聚合流过滤：优先保留标题含关键词的帖子，过滤高亮标签残留干扰 */
  private filterSearchItems(items: ThreadListItem[], keyword: string): ThreadListItem[] {
    if (keyword.length === 0) {
      return items;
    }
    const hit: ThreadListItem[] = [];
    for (const it of items) {
      if (it.title.indexOf(keyword) >= 0) {
        hit.push(it);
      }
    }
    // 标题命中率过低（如分词拆开的词）时回退原列表，避免整页空白
    return hit.length >= 4 ? hit : items;
  }

  /** 按 tid 去重合并到当前列表尾部 */
  private appendRowsDedup(addition: FeedRow[]): void {
    const seen: Set<string> = new Set<string>();
    for (const r of this.rows) {
      seen.add(r.tid);
    }
    const fresh: FeedRow[] = [];
    for (const r of addition) {
      if (r.tid.length === 0 || !seen.has(r.tid)) {
        seen.add(r.tid);
        fresh.push(r);
      }
    }
    if (fresh.length > 0) {
      this.rows = this.rows.concat(fresh);
    }
  }

  /**
   * 上拉加载更多。
   * - 官方频道（含 NBA/中国篮球/国际足球等资讯类）：翻 PC 资讯板块捞官方历史帖，
   *   官方内容耗尽即停（纯官方，绝不混入个人帖）
   * - 推荐频道：walkingStreet cursor 分页（无限）
   * - 普通话题频道：PC 站 page 分页（无限）
   * - 热榜/赛程：固定榜单，无历史
   */
  private async loadMore(): Promise<void> {
    if (this.loadingMore || !this.hasMore || this.state !== LoadState.Ready) {
      return;
    }
    const ch: ChannelDef = ChannelCatalog.find(this.activeChannelId);
    const isRecommend: boolean = ch.kind === ChannelKind.RECOMMEND;
    const isTopic: boolean = ch.kind === ChannelKind.TOPIC;
    const isSearch: boolean = ch.kind === ChannelKind.SEARCH;
    // 官方频道（含资讯类）：有官方号配置与板块才能捞历史
    const isOfficial: boolean = ch.officialSources.length > 0 && ch.topicId > 0 && !this.officialFallback;
    // 热榜/赛程为固定榜单；其余无官方号也无分页的频道同样不可加载
    const isLol: boolean = ch.id === 'lol';
    if (ch.kind === ChannelKind.HOT || ch.kind === ChannelKind.SCHEDULE
      || (!isOfficial && !isTopic && !isRecommend && !isSearch && !isLol)) {
      this.hasMore = false;
      return;
    }
    this.loadingMore = true;
    const seq: number = this.loadSeq;
    try {
      if (isLol) {
        // 英雄联盟：按 nid 游标继续翻官方电竞资讯流
        const lp: LolNewsPage = await LolApi.getNews(this.pageIndex + 1, this.cursor);
        if (seq !== this.loadSeq) {
          return;
        }
        this.appendRowsDedup(this.mapLolNews(lp.items));
        this.pageIndex = this.pageIndex + 1;
        this.cursor = lp.cursor;
        this.hasMore = lp.hasMore && this.pageIndex < 40;
      } else if (isOfficial) {
        // 纯官方频道（含资讯类）：翻 PC 资讯板块捞官方历史帖
        const result: OfficialPage = await this.loadMoreOfficial(ch, this.pageIndex, this.officialSeen,
          this.officialDryPages);
        if (seq !== this.loadSeq) {
          return;
        }
        this.rows = this.rows.concat(result.rows);
        this.pageIndex = result.pageIndex;
        this.officialSeen = result.seen;
        this.officialDryPages = result.dryPages;
        this.hasMore = result.hasMore;
      } else if (isRecommend) {
        const res: ThreadListPage = await HupuApi.getWalkingStreet(this.pageIndex + 1, this.cursor);
        if (seq !== this.loadSeq) {
          return;
        }
        this.rows = this.rows.concat(this.mapThreads(res.items, true));
        this.pageIndex = this.pageIndex + 1;
        this.cursor = res.cursor;
        this.hasMore = res.hasMore;
      } else if (isSearch) {
        const kwText: string = ch.keyword.length > 0 ? ch.keyword : ch.name;
        const rawItems: ThreadListItem[] = await HupuApi.searchThreads(kwText, this.pageIndex + 1);
        if (seq !== this.loadSeq) {
          return;
        }
        const items: ThreadListItem[] = this.filterSearchItems(rawItems, kwText);
        const beforeCount: number = this.rows.length;
        this.appendRowsDedup(this.mapThreads(items, false));
        this.pageIndex = this.pageIndex + 1;
        this.hasMore = rawItems.length >= 12 && this.pageIndex < 35 && this.rows.length > beforeCount;
      } else {
        // 专区/话题频道：PC 站分页（第 N 页 = /{topicId}-{N}）
        const res: ThreadListPage = await HupuApi.getForumThreads(ch.topicId, this.pageIndex + 1);
        if (seq !== this.loadSeq) {
          return;
        }
        this.rows = this.rows.concat(this.mapThreads(res.items, false));
        this.pageIndex = this.pageIndex + 1;
        this.hasMore = res.hasMore;
      }
    } catch (e) {
    } finally {
      if (seq === this.loadSeq) {
        this.loadingMore = false;
      }
    }
  }

  /** 加载频道比赛条：篮球（NBA/CBA）取最相关比赛日；足球取最相关比赛日 */
  private async loadStrip(league: string, channelName: string): Promise<StripItem[]> {
    const result: StripItem[] = [];
    if (league === 'lol') {
      const d: LolScheduleData = await LolApi.getSchedule('lol');
      const list: LolScheduleMatch[] = LolApi.pickStripMatches(d.days);
      for (const m of list) {
        const s: StripItem = new StripItem();
        s.matchId = m.matchId;
        s.title = m.matchIntroduction;
        s.homeName = m.homeName;
        s.awayName = m.awayName;
        s.homeLogo = m.homeLogo;
        s.awayLogo = m.awayLogo;
        s.homeScore = m.homeScore;
        s.awayScore = m.awayScore;
        s.homeTeamId = m.homeTeamId;
        s.awayTeamId = m.awayTeamId;
        s.stage = m.matchName.length > 0 ? m.matchName : m.matchIntroduction;
        s.leagueName = channelName;
        s.league = 'lol';
        s.done = LolApi.isDoneStatus(m.matchStatus, m.matchStatusDesc);
        s.live = LolApi.isLiveStatus(m.matchStatus, m.matchStatusDesc);
        s.status = m.matchStatus;
        s.statusDesc = m.matchStatusDesc;
        s.timeText = m.matchStatusDesc.length > 0 && s.live ? m.matchStatusDesc : m.timeText;
        s.pv = m.scoreCountText;
        s.outBizType = m.outBizType;
        s.outBizNo = m.outBizNo;
        s.scoreCountText = m.scoreCountText;
        s.intro = m.matchIntroduction;
        result.push(s);
      }
      return result;
    }
    if (league === 'soccer') {
      const list: SoccerMatchItem[] = await SoccerApi.getRelevantMatches();
      for (const m of list) {
        const s: StripItem = new StripItem();
        s.matchId = m.matchId;
        s.title = m.title;
        s.homeName = m.homeName;
        s.awayName = m.awayName;
        s.homeLogo = m.homeLogo;
        s.awayLogo = m.awayLogo;
        s.homeScore = m.homeScore;
        s.awayScore = m.awayScore;
        s.stage = m.title;
        s.leagueName = channelName;
        s.league = 'soccer';
        s.done = m.statusId === 4 || m.statusTxt.indexOf('结束') >= 0;
        s.live = !s.done && (m.statusId === 2 || m.statusId === 3 || m.statusTxt.indexOf('进行') >= 0 ||
          m.statusTxt.indexOf('上半场') >= 0 || m.statusTxt.indexOf('下半场') >= 0 || m.statusTxt.indexOf('中场') >= 0);
        s.status = s.done ? 'COMPLETED' : (s.live ? 'INPROGRESS' : 'NOTSTARTED');
        s.statusDesc = m.statusTxt;
        s.timeText = m.timeText;
        s.pv = m.pv;
        result.push(s);
      }
      return result;
    }
    const days: MatchDay[] = league === 'cba' ? await NbaApi.getCbaSchedule() : await NbaApi.getSchedule();
    const day: MatchDay | null = this.pickDay(days);
    if (day === null) {
      return result;
    }
    for (const m of day.matches) {
      const s: StripItem = new StripItem();
      s.matchId = m.matchId;
      s.title = m.stage;
      s.homeName = m.homeName;
      s.awayName = m.awayName;
      s.homeLogo = m.homeLogo;
      s.awayLogo = m.awayLogo;
      s.homeScore = m.homeScore;
      s.awayScore = m.awayScore;
      s.homeTeamId = m.homeTeamId;
      s.awayTeamId = m.awayTeamId;
      s.stage = m.stage;
      s.leagueName = league === 'cba' ? 'CBA' : 'NBA';
      s.league = league;
      s.done = m.status === 'COMPLETED';
      s.live = m.status === 'INPROGRESS' || m.status === 'STARTED';
      s.status = m.status;
      s.statusDesc = m.statusDesc;
      s.timeText = m.statusDesc.length > 0
        ? m.statusDesc
        : (m.matchTime.length >= 16 ? m.matchTime.substring(11, 16) : '');
      result.push(s);
    }
    return result;
  }

  /** 选最相关比赛日：今天 > 最近未来 > 最近过去 */
  private pickDay(days: MatchDay[]): MatchDay | null {
    if (days.length === 0) {
      return null;
    }
    const now: Date = new Date();
    const y: number = now.getFullYear();
    const mo: number = now.getMonth() + 1;
    const da: number = now.getDate();
    const todayStr: string = `${y}${mo < 10 ? '0' + mo : mo}${da < 10 ? '0' + da : da}`;
    let future: MatchDay | null = null;
    let past: MatchDay | null = null;
    for (const d of days) {
      if (d.day === todayStr) {
        return d;
      }
      if (d.day > todayStr) {
        if (future === null || d.day < future.day) {
          future = d;
        }
      } else {
        if (past === null || d.day > past.day) {
          past = d;
        }
      }
    }
    return future !== null ? future : past;
  }

  /** 点击比赛条：任何状态都可进入详情（进行中看实时评分，已结束看球员评分） */
  private openStrip(s: StripItem): void {
    if (s.matchId.length === 0) {
      return;
    }
    const status: string = s.status !== undefined ? s.status : '';
    const desc: string = s.statusDesc !== undefined ? s.statusDesc : s.timeText;
    const param: string = `${s.matchId}||${s.homeTeamId}||${s.awayTeamId}||${s.homeName}||${s.awayName}||${s.homeScore}||${s.awayScore}||${s.homeLogo}||${s.awayLogo}||${s.stage}||${s.leagueName}||${status}||${desc}`;
    if (s.league === 'lol') {
      const p: LolMatchNavPayload = new LolMatchNavPayload();
      p.matchId = s.matchId;
      p.outBizType = s.outBizType ?? '';
      p.outBizNo = s.outBizNo ?? '';
      p.homeName = s.homeName;
      p.awayName = s.awayName;
      p.homeLogo = s.homeLogo;
      p.awayLogo = s.awayLogo;
      p.homeScore = s.homeScore;
      p.awayScore = s.awayScore;
      p.intro = (s.intro ?? '').length > 0 ? (s.intro ?? '') : s.title;
      p.stageShort = s.stage;
      p.status = status;
      p.statusDesc = desc;
      p.scoreCountText = s.scoreCountText ?? '';
      this.pageStack.pushPathByName(RouteName.LOL_MATCH_SCORE, JSON.stringify(p));
      return;
    }
    if (s.league === 'soccer') {
      this.pageStack.pushPathByName(RouteName.MATCH_REPORT, param);
      return;
    }
    this.pageStack.pushPathByName(RouteName.MATCH_SCORE, param);
  }

  private indexOfChannel(id: string): number {
    for (let i = 0; i < this.channels.length; i++) {
      if (this.channels[i].id === id) {
        return i;
      }
    }
    return -1;
  }

  /** 切换频道并同步频道栏位置 */
  private switchToIndex(idx: number): void {
    if (idx < 0 || idx >= this.channels.length) {
      return;
    }
    const id: string = this.channels[idx].id;
    const curIdx: number = this.indexOfChannel(this.activeChannelId);
    if (curIdx >= 0 && idx !== curIdx) {
      this.lastSwitchDir = idx > curIdx ? 1 : -1;
    }
    if (id !== this.activeChannelId) {
      AppStorage.setOrCreate<string>('activeChannelId', id);
      // 直连持久化：不依赖 @Watch 时序，确保下次启动恢复
      this.saveLastChannel(id);
    }
    try {
      this.channelScroller.scrollToIndex(idx, true, ScrollAlign.CENTER);
    } catch (e) {
    }
  }

  private ensureThresholds(): void {
    if (this.tapThresholdPx <= 0) {
      try {
        this.tapThresholdPx = this.getUIContext().vp2px(10);
        this.swipeThresholdPx = this.getUIContext().vp2px(28);
        this.resolvePx = this.getUIContext().vp2px(10);
      } catch (e) {
        this.tapThresholdPx = 26;
        this.swipeThresholdPx = 74;
        this.resolvePx = 26;
      }
    }
  }

  /**
   * 内容区触摸：横向跟手切频道；纵向不拦截，交给列表滚动。
   * 旧实现里父容器 onTouch 与列表滚动竞争同一事件流，横向滑动经常被列表滚动吃掉（"划不动"）。
   * 现改为：先小窗内判定方向，确认横向后列表侧 onTouchIntercept 返回 Block 让出事件，跟手不被抢。
   */
  private onContentTouch(e: TouchEvent): void {
    this.ensureThresholds();
    if (e.type === TouchType.Down) {
      this.scrollArmed = false;
      if (e.touches.length !== 1 || this.state !== LoadState.Ready) {
        this.panState = 0;
        return;
      }
      this.panState = 1;
      this.swipeStartX = e.touches[0].windowX;
      this.swipeStartY = e.touches[0].windowY;
      this.swipeLastX = this.swipeStartX;
      this.swipeLastY = this.swipeStartY;
    } else if (e.type === TouchType.Move) {
      if (e.touches.length !== 1) {
        this.panState = 0;
        return;
      }
      this.swipeLastX = e.touches[0].windowX;
      this.swipeLastY = e.touches[0].windowY;
      const dx: number = this.swipeLastX - this.swipeStartX;
      const dy: number = this.swipeLastY - this.swipeStartY;
      const absX: number = dx < 0 ? -dx : dx;
      const absY: number = dy < 0 ? -dy : dy;
      if (this.panState === 1 && (absX > this.resolvePx || absY > this.resolvePx)) {
        if (absX > absY) {
          // 横向：进入跟手（列表侧由 onTouchIntercept 感知 panState 后主动放行事件）
          this.panState = 2;
        } else {
          // 纵向：放弃手势，滚动完全交给列表
          this.panState = 3;
        }
      }
      if (this.panState === 2) {
        // px → vp 转换：windowX 是 px，enterOffsetX 用于 .translate（vp 域）
        // 高密度屏幕上 px 位移远大于 vp，不转换会导致跟手速度失真（手指移动一点内容飞很远）
        let off: number = this.getUIContext().px2vp(dx);
        if (off > 56) {
          off = 56;
        }
        if (off < -56) {
          off = -56;
        }
        this.enterOffsetX = off;
      }
    } else {
      const curPan: number = this.panState;
      this.panState = 0;
      if (curPan !== 2) {
        return;
      }
      // Cancel（被系统中断）只做弹性回位，不触发频道切换
      if (e.type === TouchType.Cancel) {
        if (this.enterOffsetX !== 0 || this.contentAlpha !== 1) {
          this.getUIContext().animateTo({ duration: 160, curve: Curve.FastOutSlowIn }, () => {
            this.contentAlpha = 1;
            this.enterOffsetX = 0;
          });
        }
        return;
      }
      const dx: number = this.swipeLastX - this.swipeStartX;
      const dy: number = this.swipeLastY - this.swipeStartY;
      const absX: number = dx < 0 ? -dx : dx;
      const absY: number = dy < 0 ? -dy : dy;
      let switched: boolean = false;
      if (absX >= this.swipeThresholdPx && absX > absY) {
        const idx: number = this.indexOfChannel(this.activeChannelId);
        const targetIdx: number = dx < 0 ? idx + 1 : idx - 1;
        if (idx >= 0 && targetIdx >= 0 && targetIdx < this.channels.length) {
          // 立即播放旧内容滑出动画（不等网络），方向与手势一致
          const dir: number = dx < 0 ? -1 : 1;
          this.getUIContext().animateTo({ duration: 140, curve: Curve.EaseOut }, () => {
            this.contentAlpha = 0;
            this.enterOffsetX = 48 * dir;
          });
          this.switchToIndex(targetIdx);
          switched = true;
        }
      }
      if (!switched && (this.enterOffsetX !== 0 || this.contentAlpha !== 1)) {
        // 未达标：弹性回位
        this.getUIContext().animateTo({ duration: 160, curve: Curve.FastOutSlowIn }, () => {
          this.contentAlpha = 1;
          this.enterOffsetX = 0;
        });
      }
    }
  }

  /**
   * 列表触摸拦截：横向跟手期间返回 Block，让列表不再接收触摸、滚动立即停止，
   * 事件交回父容器完成切频道手势（解决列表滚动与横向滑动互相抢事件"划不动"）。
   */
  private feedTouchIntercept(): HitTestMode {
    return this.panState === 2 ? HitTestMode.Block : HitTestMode.Default;
  }

  /** 有效点击：位移小 + 列表未发生滚动 + 按压时长 < 400ms（防滑动/滚动误触跳帖） */
  private isValidTap(): boolean {
    if (this.mutePressed) {
      // 落在视频静音按钮上：只切静音，不进帖子
      return false;
    }
    if (this.videoTapPressed) {
      // 落在视频播放按钮上（自动播放关闭时手动点播）：只播视频，不进帖子
      return false;
    }
    return !this.itemMoved && !this.scrollArmed && (Date.now() - this.pressStartTs) < 400;
  }

  /** 列表项按下 */
  private itemTouchDown(e: TouchEvent): void {
    this.ensureThresholds();
    this.pressStartTs = Date.now();
    if (e.touches.length > 0) {
      this.itemStartX = e.touches[0].windowX;
      this.itemStartY = e.touches[0].windowY;
      this.itemMoved = false;
    }
  }

  /** 列表项移动：超过点击阈值即标记为滑动 */
  private itemTouchMove(e: TouchEvent): void {
    if (this.itemMoved || e.touches.length === 0) {
      return;
    }
    const dx: number = e.touches[0].windowX - this.itemStartX;
    const dy: number = e.touches[0].windowY - this.itemStartY;
    const absX: number = dx < 0 ? -dx : dx;
    const absY: number = dy < 0 ? -dy : dy;
    if (absX > this.tapThresholdPx || absY > this.tapThresholdPx) {
      this.itemMoved = true;
    }
  }

  @Builder
  HeaderBar() {
    Row({ space: 8 }) {
      Text('Hupu Luna')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.brand_primary'))
        .maxLines(1)
      Row() {
        Text('搜索帖子、球队、球员')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .layoutWeight(1)
      .height(34)
      .padding({ left: 12, right: 12 })
      .backgroundColor($r('app.color.tag_bg'))
      .borderRadius(17)
      .onClick(() => {
        this.pageStack.pushPathByName(RouteName.SEARCH, '');
      })

      Text('搜索')
        .fontSize(13)
        .fontColor(Color.White)
        .padding({ left: 14, right: 14, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.brand_primary'))
        .borderRadius(17)
        .onClick(() => {
          this.pageStack.pushPathByName(RouteName.SEARCH, '');
        })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 10, bottom: 6 })
  }

  @Builder
  ChannelTab(c: ChannelDef) {
    Column({ space: 4 }) {
      Text(c.name)
        .fontSize(15)
        .fontWeight(this.activeChannelId === c.id ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.activeChannelId === c.id ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        .maxLines(1)
      Row()
        .width(20)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.activeChannelId === c.id ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .onClick(() => {
      this.switchToIndex(this.indexOfChannel(c.id));
    })
  }

  @Builder
  Footer(msg: string) {
    Text(msg)
      .fontSize(12)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .textAlign(TextAlign.Center)
      .padding({ top: 16, bottom: 24 })
  }

  @Builder
  StripCard(s: StripItem) {
    Column({ space: 6 }) {
      if (s.title.length > 0) {
        Text(s.title)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .textAlign(TextAlign.Center)
      }
      Row() {
        Row({ space: 6 }) {
          Text(s.homeName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: s.homeLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(28)
            .height(28)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)

        Column({ space: 2 }) {
          if (s.done || (s.live && s.homeScore.length > 0 && s.awayScore.length > 0)) {
            Text(`${s.homeScore} - ${s.awayScore}`)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(s.live ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
          } else {
            Text(s.timeText.length > 0 ? s.timeText : '未开始')
              .fontSize(15)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
          }
          if (s.live) {
            Text(s.statusDesc.length > 0 ? s.statusDesc : (s.timeText.length > 0 ? s.timeText : '进行中'))
              .fontSize(10)
              .fontColor($r('app.color.brand_primary'))
              .maxLines(1)
          } else if (s.done && s.pv.length > 0) {
            Text(s.pv)
              .fontSize(10)
              .fontColor($r('app.color.score_blue'))
              .maxLines(1)
          } else if (s.done && s.league !== 'soccer') {
            Text('球员评分 ›')
              .fontSize(10)
              .fontColor($r('app.color.score_blue'))
          } else if (!s.done && s.league !== 'soccer') {
            Text(s.timeText.length > 0 ? '查看详情 ›' : '未开始')
              .fontSize(10)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
          }
        }
        .width(116)
        .alignItems(HorizontalAlign.Center)

        Row({ space: 6 }) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: s.awayLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(28)
            .height(28)
          Text(s.awayName)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  FeedCard(row: FeedRow) {
    if (this.activeChannelId === 'lol') {
      this.LolNewsCard(row)
    } else if (row.officialCard) {
      this.OfficialFeedCard(row)
    } else {
      this.CompactFeedCard(row)
    }
  }

  /** 英雄联盟官方资讯卡（对齐官方图2：左侧 2 行标题+底部 N 回复 / M 亮回复，右侧封面图+视频 ▶ 角标） */
  @Builder
  LolNewsCard(row: FeedRow) {
    Row({ space: 12 }) {
      Column() {
        Text(row.title)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .lineHeight(23)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        Row({ space: 14 }) {
          Text(`${row.replies} 回复`)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          if (row.lights > 0) {
            Text(`${row.lights} 亮回复`)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .height(80)
      .justifyContent(FlexAlign.SpaceBetween)
      .alignItems(HorizontalAlign.Start)

      if (row.cover.length > 0) {
        Stack({ alignContent: Alignment.Center }) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: row.cover,
              objectFit: ImageFit.Cover,
              border: { radius: 6 }
            }
          })
            .width(120)
            .height(80)

          if (row.isVideo) {
            Text('▶')
              .fontSize(12)
              .fontColor(Color.White)
              .width(30)
              .height(30)
              .textAlign(TextAlign.Center)
              .lineHeight(30)
              .backgroundColor('#73000000')
              .borderRadius(15)
          }
        }
        .width(120)
        .height(80)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  OfficialFeedCard(row: FeedRow) {
    Column({ space: 8 }) {
      // 作者行：头像 + 昵称 + 时间
      Row({ space: 6 }) {
        if (row.userHeader.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: thumbUrl(row.userHeader, 60),
              objectFit: ImageFit.Cover,
              border: { radius: 10 }
            }
          })
            .width(20)
            .height(20)
        }
        Text(row.author.length > 0 ? row.author : '虎扑JR')
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(row.time)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 标题
      Text(row.title)
        .fontSize(17)
        .fontWeight(FontWeight.Bold)
        .lineHeight(24)
        .fontColor($r('app.color.text_primary'))
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      // 媒体区：视频（自动播放）/ 多图网格 / 单图大图
      // 注：视频帖一律走 VideoBlock（videoUrl 为空时=缓存阶段，仅显示封面+时长，不播）
      if (row.isVideo) {
        this.VideoBlock(row)
      } else if (row.pics.length >= 3) {
        Row({ space: 4 }) {
          ForEach(row.pics, (img: string, idx: number) => {
            ImageKnifeComponent({
              imageKnifeOption: {
                loadSrc: thumbUrl(img, 300),
                objectFit: ImageFit.Cover,
                border: { radius: 6 }
              }
            })
              .layoutWeight(1)
              .aspectRatio(1)
          }, (img: string, idx: number) => `p${idx}_${img}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else if (row.pics.length === 2) {
        Row({ space: 4 }) {
          ForEach(row.pics, (img: string, idx: number) => {
            ImageKnifeComponent({
              imageKnifeOption: {
                loadSrc: thumbUrl(img, 300),
                objectFit: ImageFit.Cover,
                border: { radius: 6 }
              }
            })
              .layoutWeight(1)
              .aspectRatio(1.33)
          }, (img: string, idx: number) => `p${idx}_${img}`)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else if (row.pics.length === 1 || (row.pics.length === 0 && row.cover.length > 0)) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: thumbUrl(row.pics.length === 1 ? row.pics[0] : row.cover, 640),
              objectFit: ImageFit.Cover,
              border: { radius: 6 }
            }
          })
            // 视频贴缺播放地址时兜底：仍按满宽横条展示封面
            .width(row.isVideo ? this.contentWidthVp() : this.singleBox(row).w)
            .height(row.isVideo ? this.mediaHeight(row) : this.singleBox(row).h)
          if (row.isVideo) {
            Text(row.videoDur.length > 0 ? row.videoDur : '视频')
              .fontSize(10)
              .fontColor(Color.White)
              .backgroundColor('#80000000')
              .borderRadius(3)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .margin(6)
          }
        }
        .width(this.singleBox(row).w)
      }

      // 神回复（亮评）：官方推荐流高亮评论
      if (row.lightReplyContent.length > 0) {
        this.LightReplyBlock(row)
      }

      // 底部数据栏：浏览 / 回复 / 亮 / 分享
      Row({ space: 16 }) {
        if (row.viewNum > 0) {
          Text(`${compactCount(row.viewNum)} 浏览`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        Text(`${compactCount(row.replies)} 回复`)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
        Text(`${compactCount(row.lights)} 亮`)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
        if (row.shareNum > 0) {
          Text(`${compactCount(row.shareNum)} 分享`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding({ top: 12, bottom: 12 })
  }

  /**
   * 视频区：Video 播放器层常驻不随滚动销毁（暂停保留最后一帧、续播不重载）；
   * 非当前播放目标时仅叠加轻量播放按钮与时长角标，画面平滑过渡不闪黑。
   */
  @Builder
  VideoBlock(row: FeedRow) {
    Stack({ alignContent: Alignment.BottomEnd }) {
      Stack({ alignContent: Alignment.Center }) {
        // 常驻底图封面：无论播放器处于何种状态，底下都有封面兜底，物理上杜绝黑底露出
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: thumbUrl(row.cover, 640),
            objectFit: ImageFit.Cover
          }
        })
          .width('100%')
          .height(this.mediaHeight(row))

        // 有有效播放地址即挂载常驻播放层（未成为播放目标时保持未挂载 Video 或仅暂停，一旦播过即常驻）
        if (row.videoUrl.length > 0) {
          FeedVideoLayer({
            src: row.videoUrl,
            active: this.playingTid === row.tid && this.pageVisible,
            muted: this.videoMuted,
            heightVp: this.mediaHeight(row),
            coverUrl: row.cover
          })
        }

        // 非当前播放目标时显示居中小播放按钮（点击手动起播该条，不进帖子）
        if (this.playingTid !== row.tid) {
          Column() {
            Text('▶')
              .fontSize(16)
              .fontColor(Color.White)
          }
          .width(46)
          .height(46)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#59000000')
          .borderRadius(23)
          .onTouch((e: TouchEvent) => {
            if (e.type === TouchType.Down) {
              this.videoTapPressed = true;
            } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
              setTimeout(() => {
                this.videoTapPressed = false;
              }, 0);
            }
          })
          .onClick(() => {
            if (row.videoUrl.length > 0) {
              this.startPlay(row.tid);
            }
          })
        }
      }
      .width('100%')
      .height(this.mediaHeight(row))

      // 底部浮层：播放时左下角只有静音小喇叭（官方样式），未播放时右下角显示时长
      if (this.playingTid === row.tid || row.videoDur.length > 0) {
        Row() {
          if (this.playingTid === row.tid) {
            Row() {
              SymbolGlyph(this.videoMuted
                ? $r('sys.symbol.speaker_slash')
                : $r('sys.symbol.speaker_wave_3'))
                .fontSize(15)
                .fontColor([Color.White])
            }
            .width(28)
            .height(28)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#59000000')
            .borderRadius(14)
            .onTouch((e: TouchEvent) => {
              this.onMuteTouch(e);
            })
            .onClick(() => {
              this.videoMuted = !this.videoMuted;
            })
          }
          Blank()
          if (row.videoDur.length > 0 && this.playingTid !== row.tid) {
            Text(row.videoDur)
              .fontSize(10)
              .fontColor(Color.White)
              .backgroundColor('#80000000')
              .borderRadius(3)
              .padding({ left: 5, right: 5, top: 2, bottom: 2 })
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding(8)
      }
    }
    .width('100%')
    .borderRadius(8)
    .clip(true)
    .onVisibleAreaChange([0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0], (_isVisible: boolean, ratio: number) => {
      // 无有效播放地址（缓存阶段）不参与自动播放，避免加载过期链接黑屏
      if (row.videoUrl.length > 0) {
        this.onVideoAreaChange(row.tid, ratio);
      } else {
        this.videoRatios.delete(row.tid);
      }
    })
  }

  /** 神回复（亮评）块 */
  @Builder
  LightReplyBlock(row: FeedRow) {
    Column({ space: 5 }) {
      Row({ space: 6 }) {
        Text('亮')
          .fontSize(10)
          .fontColor(Color.White)
          .padding({ left: 5, right: 5, top: 1, bottom: 1 })
          .backgroundColor($r('app.color.brand_primary'))
          .borderRadius(3)
        Text(row.lightReplyUser.length > 0 ? row.lightReplyUser : 'JRs')
          .fontSize(12)
          .fontColor($r('app.color.score_blue'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        if (row.lightReplyCount > 0) {
          Text(`${compactCount(row.lightReplyCount)} 亮`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(row.lightReplyContent)
        .fontSize(13)
        .lineHeight(19)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.bg_page'))
    .borderRadius(8)
  }

  /** 紧凑卡（NBA资讯/其它频道原有样式） */
  @Builder
  CompactFeedCard(row: FeedRow) {
    Row({ space: 10 }) {
      Column({ space: 6 }) {
        Text(row.title)
          .fontSize(FontSize.title)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 8 }) {
          if (row.tag.length > 0) {
            Text(row.tag)
              .fontSize(11)
              .fontColor($r('app.color.brand_primary'))
              .maxLines(1)
          }
          if (row.author.length > 0) {
            Text(row.author)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          } else {
            Blank().layoutWeight(1)
          }
          Text(row.time)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        Row({ space: 10 }) {
          Blank()
          Text(row.meta)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (row.cover.length > 0) {
        Stack({ alignContent: Alignment.BottomEnd }) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: thumbUrl(row.cover, 240),
              objectFit: ImageFit.Cover,
              border: { radius: Radius.sm }
            }
          })
            .width(96)
            .height(72)
          if (row.isVideo) {
            Text(row.videoDur.length > 0 ? row.videoDur : '视频')
              .fontSize(10)
              .fontColor(Color.White)
              .backgroundColor('#80000000')
              .borderRadius(3)
              .padding({ left: 4, right: 4, top: 1, bottom: 1 })
              .margin(4)
          }
        }
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  RankRow(item: HotRankItem) {
    Row({ space: 12 }) {
      Text(`${item.rank}`)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(item.rank <= 3 ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
        .width(26)
        .textAlign(TextAlign.Center)
      Column({ space: 4 }) {
        Text(item.tagName)
          .fontSize(15)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Row({ space: 8 }) {
          if (item.competitionType.length > 0) {
            Text(item.competitionType)
              .fontSize(10)
              .fontColor($r('app.color.brand_primary'))
              .padding({ left: 5, right: 5, top: 1, bottom: 1 })
              .backgroundColor($r('app.color.tag_bg'))
              .borderRadius(4)
          }
          Text(`热度 ${formatHeat(item.heat)}`)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
          if (item.updateDesc.length > 0) {
            Text(item.updateDesc)
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
        }
        .width('100%')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text('›')
        .fontSize(18)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  MatchRow(m: MatchItem) {
    Column({ space: 6 }) {
      Row() {
        Row({ space: 6 }) {
          Text(m.homeName.length > 0 ? m.homeName : '主队')
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: m.homeLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(26)
            .height(26)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.End)

        Column({ space: 2 }) {
          Text(m.homeScore.length > 0 || m.awayScore.length > 0 ? `${m.homeScore} - ${m.awayScore}` : m.statusCn)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.matchIsLive(m) ? $r('app.color.brand_primary')
              : (m.homeScore.length > 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary')))
          Text(m.homeScore.length > 0
            ? (m.statusDesc.length > 0 ? m.statusDesc : m.statusCn)
            : (m.statusDesc.length > 0 ? m.statusDesc : (m.matchTime.length >= 16 ? m.matchTime.substring(11, 16) : '')))
            .fontSize(10)
            .fontColor(this.matchIsLive(m) ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
            .maxLines(1)
        }
        .width(112)
        .alignItems(HorizontalAlign.Center)

        Row({ space: 6 }) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: m.awayLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(26)
            .height(26)
          Text(m.awayName.length > 0 ? m.awayName : '客队')
            .fontSize(14)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Start)
      }
      .width('100%')

      Row() {
        Text(m.stage)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
        Blank()
        if (this.matchIsLive(m)) {
          Text('实时评分 ›')
            .fontSize(10)
            .fontColor($r('app.color.brand_primary'))
        } else if (m.status === 'COMPLETED') {
          Text('球员评分 ›')
            .fontSize(10)
            .fontColor($r('app.color.brand_primary'))
        } else {
          Text('比赛详情 ›')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .onClick(() => {
      if (m.matchId.length === 0) {
        return;
      }
      const leagueTitle: string = this.activeLeague === 'cba' ? 'CBA' : 'NBA';
      const p: string = `${m.matchId}||${m.homeTeamId}||${m.awayTeamId}||${m.homeName}||${m.awayName}||${m.homeScore}||${m.awayScore}||${m.homeLogo}||${m.awayLogo}||${m.stage}||${leagueTitle}||${m.status}||${m.statusDesc}`;
      this.pageStack.pushPathByName(RouteName.MATCH_SCORE, p);
    })
  }

  /** 比赛是否进行中 */
  private matchIsLive(m: MatchItem): boolean {
    return m.status === 'INPROGRESS' || m.status === 'STARTED';
  }

  @Builder
  ContentArea() {
    if (this.state === LoadState.Ready) {
      if (this.activeKind === ChannelKind.HOT) {
        List({ space: 0 }) {
          ForEach(this.ranks, (item: HotRankItem) => {
            ListItem() {
              Column() {
                this.RankRow(item)
                Divider().color($r('app.color.divider'))
              }
              .padding({ left: Spacing.lg, right: Spacing.lg })
              .backgroundColor($r('app.color.bg_card'))
              .onTouch((e: TouchEvent) => {
                if (e.type === TouchType.Down) {
                  this.itemTouchDown(e);
                } else if (e.type === TouchType.Move) {
                  this.itemTouchMove(e);
                } else if (e.type === TouchType.Up) {
                  if (this.isValidTap()) {
                    this.pageStack.pushPathByName(RouteName.TAG_THREADS, `${item.tagId}|${item.tagName}`);
                  }
                }
              })
            }
          }, (item: HotRankItem) => `rank_${item.tagId}`)
          ListItem() {
            this.Footer('榜单每 10 分钟更新')
          }
        }
        .cachedCount(3)
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
        .onTouchIntercept((): HitTestMode => {
          return this.feedTouchIntercept();
        })
        .onScrollStart(() => {
          this.scrollArmed = true;
        })
        .onScrollStop(() => {
          this.scrollArmed = false;
        })
      } else if (this.activeKind === ChannelKind.SCHEDULE) {
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 0 }) {
            ForEach(this.days, (day: MatchDay) => {
              ListItem() {
                Row() {
                  Text(day.dayLabel.length > 0 ? day.dayLabel : day.day)
                    .fontSize(12)
                    .fontWeight(FontWeight.Medium)
                    .fontColor($r('app.color.text_secondary'))
                }
                .width('100%')
                .padding({ left: Spacing.lg, right: Spacing.lg, top: 10, bottom: 6 })
                .backgroundColor($r('app.color.bg_page'))
              }

              ForEach(day.matches, (m: MatchItem) => {
                ListItem() {
                  Column() {
                    this.MatchRow(m)
                    Divider().color($r('app.color.divider'))
                  }
                  .padding({ left: Spacing.lg, right: Spacing.lg })
                  .backgroundColor($r('app.color.bg_card'))
                }
              }, (m: MatchItem, idx: number) => `${day.day}_${m.matchId}_${idx}`)
            }, (day: MatchDay) => `day_${day.day}`)
          }
          .cachedCount(3)
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .onTouchIntercept((): HitTestMode => {
            return this.feedTouchIntercept();
          })
          .onScrollStart(() => {
            this.scrollArmed = true;
          })
          .onScrollStop(() => {
            this.scrollArmed = false;
          })
        }
        .onRefreshing(() => {
          this.loadActive(false);
        })
        .width('100%')
        .height('100%')
      } else {
        Refresh({ refreshing: $$this.refreshing }) {
          List({ space: 0 }) {
            if (this.strip.length > 0) {
              ForEach(this.strip, (s: StripItem) => {
                ListItem() {
                  Column() {
                    this.StripCard(s)
                    Divider().color($r('app.color.divider'))
                  }
                  .padding({ left: Spacing.lg, right: Spacing.lg })
                  .backgroundColor($r('app.color.bg_card'))
                  .onTouch((e: TouchEvent) => {
                    if (e.type === TouchType.Down) {
                      this.itemTouchDown(e);
                    } else if (e.type === TouchType.Move) {
                      this.itemTouchMove(e);
                    } else if (e.type === TouchType.Up) {
                      if (this.isValidTap()) {
                        this.openStrip(s);
                      }
                    }
                  })
                }
              }, (s: StripItem) => `strip_${s.matchId}`)
            }
            if (this.activeLeague.length > 0) {
              ListItem() {
                Column() {
                  Row({ space: 6 }) {
                    Text('🔥')
                      .fontSize(15)
                    Text('查看近期全部热门比赛')
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(this.activeLeague === 'lol' ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
                    Text('›')
                      .fontSize(16)
                      .fontColor(this.activeLeague === 'lol' ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
                  }
                  .width('100%')
                  .height(46)
                  .justifyContent(FlexAlign.Center)
                  Divider().color($r('app.color.divider'))
                }
                .backgroundColor($r('app.color.bg_card'))
                .onTouch((e: TouchEvent) => {
                  if (e.type === TouchType.Down) {
                    this.itemTouchDown(e);
                  } else if (e.type === TouchType.Move) {
                    this.itemTouchMove(e);
                  } else if (e.type === TouchType.Up) {
                    if (this.isValidTap()) {
                      if (this.activeLeague === 'lol') {
                        this.pageStack.pushPathByName(RouteName.LOL_SCHEDULE, '英雄联盟赛事');
                        return;
                      }
                      const name: string = ChannelCatalog.find(this.activeChannelId).name;
                      this.pageStack.pushPathByName(RouteName.MATCH_LIST, `${this.activeLeague}||${name}`);
                    }
                  }
                })
              }
            }
            ForEach(this.rows, (row: FeedRow) => {
              ListItem() {
                Column() {
                  this.FeedCard(row)
                  Divider().color($r('app.color.divider'))
                }
                .padding({ left: Spacing.lg, right: Spacing.lg })
                .backgroundColor($r('app.color.bg_card'))
                .onTouch((e: TouchEvent) => {
                  if (e.type === TouchType.Down) {
                    this.itemTouchDown(e);
                  } else if (e.type === TouchType.Move) {
                    this.itemTouchMove(e);
                  } else if (e.type === TouchType.Up) {
                    if (this.isValidTap() && row.tid.length > 0) {
                      this.pageStack.pushPathByName(RouteName.POST_DETAIL, row.tid);
                    }
                  }
                })
              }
            }, (row: FeedRow, idx: number) => row.tid.length > 0 ? row.tid : `row_idx_${idx}`)
            ListItem() {
              this.Footer(this.footerText())
            }
          }
          .onReachEnd(() => {
            this.loadMore();
          })
          .cachedCount(3)
          .width('100%')
          .height('100%')
          .scrollBar(BarState.Off)
          .onTouchIntercept((): HitTestMode => {
            return this.feedTouchIntercept();
          })
          .onScrollStart(() => {
            this.scrollArmed = true;
            this.onFeedScrollStart();
          })
          .onScrollStop(() => {
            this.scrollArmed = false;
            this.onFeedScrollStop();
          })
        }
        .onRefreshing(() => {
          this.loadActive(false);
        })
        .width('100%')
        .height('100%')
      }
    } else if (this.state === LoadState.Loading) {
      Scroll() {
        FeedSkeleton({ withCover: true, count: 6 })
      }
      .width('100%')
      .height('100%')
      .scrollBar(BarState.Off)
    } else {
      StateView({
        state: this.state,
        onRetry: () => {
          this.loadActive(false);
        }
      })
        .width('100%')
        .height('100%')
    }
  }

  build() {
    Column() {
      Column() {
        this.HeaderBar()
      }
      .width('100%')
      .padding({ top: px2vp(this.topAvoidPx) })
      .backgroundColor($r('app.color.bg_page'))

      Row() {
        List({ space: 18, scroller: this.channelScroller }) {
          ForEach(this.channels, (c: ChannelDef, index: number) => {
            ListItem() {
              this.ChannelTab(c)
            }
            .margin({
              left: index === 0 ? Spacing.lg : 0,
              right: index === this.channels.length - 1 ? 4 : 0
            })
          }, (c: ChannelDef) => `ch_${c.id}`)
        }
        .listDirection(Axis.Horizontal)
        .alignListItem(ListItemAlign.Center)
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .height('100%')

        Text('≡')
          .fontSize(20)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 8, right: Spacing.lg })
          .onClick(() => {
            this.pageStack.pushPathByName(RouteName.ALL_CHANNELS, '');
          })
      }
      .width('100%')
      .height(40)
      .alignItems(VerticalAlign.Center)

      if (this.staleTip) {
        Row() {
          Text('网络不太顺畅，正在展示稍早内容')
            .fontSize(FontSize.caption)
            .fontColor($r('app.color.text_secondary'))
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .padding({ top: 4, bottom: 4 })
        .backgroundColor($r('app.color.tag_bg'))
      }

      Column() {
        this.ContentArea()
      }
      .layoutWeight(1)
      .width('100%')
      .clip(true)
      .opacity(this.contentAlpha)
      .translate({ x: this.enterOffsetX })
      .onTouch((e: TouchEvent) => {
        this.onContentTouch(e);
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.bg_page'))
    .onVisibleAreaChange([0.0, 0.5, 1.0], (isVisible: boolean, ratio: number) => {
      // 首页被详情页/其它 Tab 覆盖时暂停解码，重新露出后从原进度续播（不重建 Video，无黑屏闪烁）
      const vis: boolean = isVisible && ratio >= 0.5;
      if (vis !== this.pageVisible) {
        this.pageVisible = vis;
        if (vis) {
          this.scheduleIdlePick();
        }
      }
    })
  }
}
