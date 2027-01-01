import { NbaApi } from '../network/NbaApi';
import { LolApi } from '../network/LolApi';
import {
  PlayerScoreDetail,
  ScoreBucket,
  PlayerScoreRow,
  PlayerScoreComment,
  PlayerScoreSubject,
  PlayerCommentPage
} from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { compactCount } from '../views/TagChip';
import { ImageKnifeComponent } from '@ohos/imageknife';


const STAR_COUNT: number = 5;

interface DistRowData {
  stars: number;
  pct: number;
  key: string;
}

/** 排序段落标识：""=最亮 / "latest"=最晚 / "early"=最早 */
const ORDER_HOT: string = '';
const ORDER_LATEST: string = 'latest';
const ORDER_EARLY: string = 'early';
/** 评论顶部切换栏高度（vp）：吸顶栏与分段分隔带同高，保证点按钮跳转后段落首条正好落在吸顶栏下方 */
const COMMENT_BAR_H: number = 48;
/** 最晚段在自动下滑中最多自动续到的页数（每页 10 条）：保证继续下滑能自然进入「最早」段 */
const LATEST_AUTO_MAX_PAGES: number = 8;

/** 从比分页跳入时携带的预渲染上下文（JSON 反序列化用，字段均可选以兼容旧格式） */
interface PlayerScoreNavDto {
  matchId?: string;
  playerId?: string;
  fallbackName?: string;
  teamId?: string;
  league?: string;
  homeScore?: string;
  awayScore?: string;
  homeLogo?: string;
  awayLogo?: string;
  homeTeamName?: string;
  awayTeamName?: string;
  teamLogo?: string;
  subjectBizType?: string;
  subjectNo?: string;
  row?: PlayerScoreRow;
}

/** 评论流快照：缓存已拼好的三段数据与分页游标，二次进入同一球员时首帧直接展示并后台刷新 */
class PlayerCommentSnapshot {
  hot: PlayerScoreComment[] = [];
  latest: PlayerScoreComment[] = [];
  latestCursor: string = '';
  latestHasMore: boolean = true;
  latestPage: number = 0;
  early: PlayerScoreComment[] = [];
  earlyCursor: string = '';
  earlyHasMore: boolean = true;
  commentTotal: number = 0;
  ts: number = 0;
}

/** 统一评论流中的一行：kind 0=评论 / 1=分段分隔带 / 2=空或加载状态占位 / 3=底部状态与署名 */
class CommentFeedRow {
  key: string = '';
  kind: number = 0;
  /** 所属排序段落（""=最亮 / latest=最晚 / early=最早），滚动联动据此决定按钮高亮 */
  section: string = '';
  /** 占位行文案 */
  label: string = '';
  /** 分隔带右侧小字说明 */
  hint: string = '';
  /** 评论下方是否画分隔线 */
  showDivider: boolean = false;
  comment: PlayerScoreComment = new PlayerScoreComment();
}

/** 单条评分评论组件：管理自身楼中楼展开状态，避免嵌套数组变更不刷新 */
@Component
struct ScoreCommentItem {
  @Prop @Watch('onCommentChange') comment: PlayerScoreComment;
  @Prop itemNo: string = '';
  @Prop itemBizType: string = 'basketball_item';
  @State subs: PlayerScoreComment[] = [];
  @State subTotal: number = 0;
  @State subHasMore: boolean = false;
  @State subLoading: boolean = false;
  private loadedParentId: string = '';
  private subCursor: string = '';
  private subCursors: Set<string> = new Set();

  aboutToAppear(): void {
    this.syncSubs();
  }

  onCommentChange(_propName: string): void {
    if (this.comment.commentId !== this.loadedParentId) {
      this.subCursors.clear();
      this.subCursor = '';
      this.syncSubs();
    }
  }

  private syncSubs(): void {
    this.loadedParentId = this.comment.commentId;
    this.subs = this.comment.subComments.slice();
    this.subTotal = Math.max(this.comment.subCommentCount, this.subs.length);
    this.subHasMore = this.comment.subHasMore;
  }

  private async loadMoreSubs(): Promise<void> {
    if (this.subLoading) {
      return;
    }
    const useCursor: string = this.subCursor.length > 0 ? this.subCursor : '';
    if (this.subCursor.length > 0) {
      if (this.subCursors.has(this.subCursor)) {
        this.subHasMore = false;
        return;
      }
      this.subCursors.add(this.subCursor);
    }
    this.subLoading = true;
    try {
      const page: PlayerCommentPage =
        await NbaApi.getSubComments(this.itemNo, this.comment.commentId, useCursor, this.itemBizType);
      const merged: PlayerScoreComment[] = this.subs.slice();
      for (const it of page.list) {
        const dup: boolean = merged.some((m: PlayerScoreComment) => m.commentId === it.commentId && m.commentId.length > 0);
        if (!dup) {
          merged.push(it);
        }
      }
      this.subs = merged;
      this.subTotal = Math.max(this.subTotal, page.commentCount, merged.length);
      this.subCursor = page.cursor;
      this.subHasMore = page.hasMore && page.cursor.length > 0 && merged.length > 0;
      if (merged.length === 0 || (!this.subHasMore && merged.length >= this.subTotal)) {
        this.subHasMore = false;
      }
    } catch (e) {
      // 加载失败保持现状，允许再次点击
    } finally {
      this.subLoading = false;
    }
  }

  private filledStars(v: number): number {
    let n: number = Math.round(v / 2);
    if (n < 0) {
      n = 0;
    }
    if (n > STAR_COUNT) {
      n = STAR_COUNT;
    }
    return n;
  }

  private metaText(): string {
    return `${this.comment.timeText}${this.comment.location.length > 0 ? '  ' + this.comment.location : ''}`;
  }

  @Builder
  LightIcon(size: number) {
    SymbolGlyph($r('sys.symbol.hand_thumbsup'))
      .fontSize(size)
      .fontColor([$r('app.color.text_tertiary')])
  }

  @Builder
  StarRow(score: number, size: number) {
    Row({ space: 2 }) {
      ForEach([0, 1, 2, 3, 4], (i: number) => {
        Text('★')
          .fontSize(size)
          .fontColor(i < this.filledStars(score) ? $r('app.color.score_blue') : $r('app.color.text_tertiary'))
      }, (i: number) => `s_${i}`)
    }
  }

  @Builder
  SubCommentListView() {
    Column({ space: 10 }) {
      ForEach(this.subs, (sc: PlayerScoreComment, sIdx: number) => {
        Column({ space: 4 }) {
          Text() {
            Span(sc.userName.length > 0 ? sc.userName : '虎扑JR')
              .fontSize(12)
              .fontColor($r('app.color.score_blue'))
            if (sc.replyToUser.length > 0) {
              Span(` 回复 @${sc.replyToUser}：`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            } else {
              Span('：')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            Span(sc.content)
              .fontSize(13)
              .fontColor($r('app.color.text_primary'))
          }
          .lineHeight(19)
          .width('100%')

          Row({ space: 10 }) {
            Text(`${sc.timeText}${sc.location.length > 0 ? '  ' + sc.location : ''}`)
              .fontSize(10)
              .fontColor($r('app.color.text_tertiary'))
            Blank()
            if (sc.lightCount > 0) {
              Row({ space: 3 }) {
                this.LightIcon(11)
                Text(compactCount(sc.lightCount))
                  .fontSize(10)
                  .fontColor($r('app.color.text_tertiary'))
              }
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }, (sc: PlayerScoreComment, sIdx: number) => `sub_${sc.commentId || sIdx}_${sIdx}`)

      if (this.subHasMore || this.subs.length < this.subTotal) {
        Row({ space: 4 }) {
          if (this.subLoading) {
            LoadingProgress().width(12).height(12).color($r('app.color.score_blue'))
          }
          Text(this.subLoading ? '回复加载中...' : `展开更多回复（共 ${this.subTotal} 条）`)
            .fontSize(12)
            .fontColor($r('app.color.score_blue'))
        }
        .width('100%')
        .padding({ top: 4 })
        .onClick(() => {
          this.loadMoreSubs();
        })
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor($r('app.color.tag_bg'))
    .borderRadius(8)
    .margin({ top: 4 })
  }

  build() {
    Row({ space: 10 }) {
      // 头像
      if (this.comment.avatar.length > 0) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.comment.avatar,
            objectFit: ImageFit.Cover,
            border: { radius: 18 }
          }
        })
          .width(36)
          .height(36)
      } else {
        Column() {
          Text('虎')
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor($r('app.color.tag_bg'))
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      }

      // 主内容列
      Column({ space: 6 }) {
        Text(this.comment.userName.length > 0 ? this.comment.userName : '虎扑JR')
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        if (this.comment.score > 0) {
          this.StarRow(this.comment.score, 12)
        }

        if (this.comment.content.length > 0) {
          Text(this.comment.content)
            .fontSize(15)
            .lineHeight(23)
            .fontColor($r('app.color.text_primary'))
            .width('100%')
        }

        if (this.comment.images.length > 0) {
          Row({ space: 8 }) {
            ForEach(this.comment.images.slice(0, 4), (u: string, uIdx: number) => {
              ImageKnifeComponent({
                imageKnifeOption: {
                  loadSrc: u,
                  objectFit: ImageFit.Cover,
                  border: { radius: 4 }
                }
              })
                .width(58)
                .height(58)
            }, (u: string, uIdx: number) => `img_${uIdx}`)
          }
        }

        // 时间 / IP 属地 / 点亮
        Row() {
          Text(this.metaText())
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
          Blank()
          if (this.comment.lightCount > 0) {
            Row({ space: 4 }) {
              this.LightIcon(13)
              Text(compactCount(this.comment.lightCount))
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
          }
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .margin({ top: 2 })

        // 内嵌楼中楼回复
        if (this.subs.length > 0 || this.subHasMore) {
          this.SubCommentListView()
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ top: 12, bottom: 12 })
  }
}

/** 球员评分详情页（官方风格：对阵横幅 + 球员数据 + 评分分布 + 亮回复/评论流） */
@Component
export struct PlayerScoreDetailPage {
  /** 格式："matchId||playerId||fallbackName||teamId||league(可选 NBA/CBA)" */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @StorageLink('topAvoidPx') topAvoidPx: number = 0;
  @State detail: PlayerScoreDetail = new PlayerScoreDetail();
  @State state: LoadState = LoadState.Loading;
  @State fallbackName: string = '';
  /** 三段评论数据：自上而下依次为 最亮 → 最晚 → 最早 */
  @State hotList: PlayerScoreComment[] = [];
  @State latestList: PlayerScoreComment[] = [];
  @State earlyList: PlayerScoreComment[] = [];
  /** 拼成单一信息流的扁平行（含分段分隔带与状态行），供 List 按固定索引渲染与跳转 */
  @State feedRows: CommentFeedRow[] = [];
  @State commentsState: LoadState = LoadState.Loading;
  /** 当前高亮的段落（点按钮立即置位；手动下滑时随所在段落自然切换） */
  @State activeOrder: string = ORDER_HOT;
  /** 评论内标题栏滑出屏幕后是否显示吸顶切换栏 */
  @State showStickyHeader: boolean = false;
  @State commentTotal: number = 0;

  private matchId: string = '';
  private playerId: string = '';
  private teamId: string = '';
  private league: string = 'NBA';
  private itemNo: string = '';
  private subjectBizType: string = 'basketball_item';
  private esportsSubjectNo: string = '';

  private isEsports(): boolean {
    return this.league === 'LOL';
  }
  private rosterRows: PlayerScoreRow[] | null = null;
  private rosterHotComment: PlayerScoreComment | null = null;
  private mainScroller: Scroller = new Scroller();
  /** 请求代次：切页/重试时自增，丢弃过期异步回调 */
  private loadSeq: number = 0;
  /** 全局评论去重（优先级：最亮 > 最晚 > 最早，同一评论在整版信息流里只出现一次） */
  private seenCommentIds: Set<string> = new Set();
  private latestCursor: string = '';
  private latestHasMore: boolean = true;
  private latestLoading: boolean = false;
  private latestPage: number = 0;
  private latestSeenCursors: Set<string> = new Set();
  private earlyCursor: string = '';
  private earlyHasMore: boolean = true;
  private earlyLoading: boolean = false;
  private earlySeenCursors: Set<string> = new Set();
  /** 点按钮平滑滚动期间暂时屏蔽滚动联动抢高亮 */
  private scrollSpyMutedUntil: number = 0;
  /** 是否已带出比分页的球员名单行（带出的数据无需等待名单网络） */
  private hasParamRow: boolean = false;
  private subjLoaded: boolean = false;
  private commentsStarted: boolean = false;
  private rosterReadyP: Promise<void> = Promise.resolve();
  /** 同会话内球员评论快照缓存（5 分钟内二次进入秒开，并后台静默刷新） */
  private static commentSnapshots: Map<string, PlayerCommentSnapshot> = new Map();
  private static readonly SNAPSHOT_TTL_MS: number = 5 * 60 * 1000;

  aboutToAppear(): void {
    const d: PlayerScoreDetail = new PlayerScoreDetail();
    if (this.param.trim().startsWith('{')) {
      try {
        const dto = JSON.parse(this.param) as PlayerScoreNavDto;
        this.matchId = dto.matchId ?? '';
        this.playerId = dto.playerId ?? '';
        this.fallbackName = dto.fallbackName ?? '';
        this.teamId = dto.teamId ?? '';
        if (dto.league && dto.league.length > 0) {
          const lg: string = dto.league.toUpperCase();
          this.league = lg === 'CBA' ? 'CBA' : (lg === 'LOL' || lg === 'LPL' || lg === 'LCK' || lg === 'LCC' ? 'LOL' : 'NBA');
        }
        if (this.league === 'LOL') {
          const sbt: string = dto.subjectBizType ?? '';
          this.subjectBizType = sbt.length > 0 ? sbt : 'lol_item';
          this.esportsSubjectNo = dto.subjectNo ?? '';
        }
        d.homeScore = dto.homeScore ?? '';
        d.awayScore = dto.awayScore ?? '';
        d.homeLogo = dto.homeLogo ?? '';
        d.awayLogo = dto.awayLogo ?? '';
        d.homeTeamName = dto.homeTeamName ?? '';
        d.awayTeamName = dto.awayTeamName ?? '';
        d.teamLogo = dto.teamLogo ?? '';
        if (this.league === 'LOL') {
          d.bgColor = '#3D5A80';
        }
        if (dto.row) {
          this.hasParamRow = true;
          this.applyRosterRowToDetail(d, dto.row, true);
        }
      } catch (e) {
      }
    } else {
      const parts: string[] = this.param.split('||');
      if (parts.length >= 2) {
        this.matchId = parts[0];
        this.playerId = parts[1];
      }
      if (parts.length >= 3) {
        this.fallbackName = parts[2];
      }
      if (parts.length >= 4) {
        this.teamId = parts[3];
      }
      if (parts.length >= 5 && parts[4].length > 0) {
        this.league = parts[4].toUpperCase() === 'CBA' ? 'CBA' : 'NBA';
      }
    }
    if (d.playerName.length === 0) {
      d.playerName = this.fallbackName;
    }
    this.detail = d;
    // 首帧直接 Ready：资料卡/比分头立即渲染，分布/评论各自异步增量填充
    this.state = LoadState.Ready;

    if (this.isEsports()) {
      if (this.esportsSubjectNo.length > 0) {
        this.itemNo = this.esportsSubjectNo;
        this.subjLoaded = true;
        this.commentsStarted = true;
        const ed: PlayerScoreDetail = this.copyDetail(this.detail);
        ed.hasSubject = true;
        ed.subjectNo = this.itemNo;
        this.detail = ed;
        this.loadComments(true);
      }
      this.load();
      return;
    }

    // 若上一场评分页已预取过本场评分主体，首帧同步解析 itemNo 并立刻发起评论请求
    const memSubs: PlayerScoreSubject[] | undefined = NbaApi.peekMatchScoreSubjects(this.matchId);
    if (memSubs && memSubs.length > 0) {
      this.subjLoaded = true;
      this.applySubjects(memSubs);
    }
    this.load();
  }

  private toIntSafe(s: string, defVal: number): number {
    if (s.length === 0) {
      return defVal;
    }
    const n: number = Number.parseInt(s);
    return Number.isNaN(n) ? defVal : n;
  }

  private copyDetail(src: PlayerScoreDetail): PlayerScoreDetail {
    const d: PlayerScoreDetail = new PlayerScoreDetail();
    d.playerName = src.playerName;
    d.alias = src.alias;
    d.number = src.number;
    d.position = src.position;
    d.photo = src.photo;
    d.mins = src.mins;
    d.pts = src.pts;
    d.reb = src.reb;
    d.asts = src.asts;
    d.stl = src.stl;
    d.blk = src.blk;
    d.twoPoints = src.twoPoints;
    d.threePoints = src.threePoints;
    d.ft = src.ft;
    d.fgp = src.fgp;
    d.tpp = src.tpp;
    d.plusMinus = src.plusMinus;
    d.scoreAvg = src.scoreAvg;
    d.scoreCount = src.scoreCount;
    d.buckets = src.buckets.slice();
    d.comments = src.comments;
    d.subjectNo = src.subjectNo;
    d.hasSubject = src.hasSubject;
    d.bgColor = src.bgColor;
    d.teamLogo = src.teamLogo;
    d.desc = src.desc;
    d.homeTeamName = src.homeTeamName;
    d.awayTeamName = src.awayTeamName;
    d.homeScore = src.homeScore;
    d.awayScore = src.awayScore;
    d.homeLogo = src.homeLogo;
    d.awayLogo = src.awayLogo;
    d.matchDateText = src.matchDateText;
    return d;
  }

  private applyRosterRowToDetail(d: PlayerScoreDetail, r: PlayerScoreRow, forceStats: boolean): void {
    if (d.playerName.length === 0) {
      d.playerName = r.name;
    }
    if (d.number.length === 0 || forceStats) {
      d.number = r.number;
    }
    if (d.position.length === 0 || forceStats) {
      d.position = r.position;
    }
    if (d.photo.length === 0 || forceStats) {
      d.photo = r.photo;
    }
    if (d.mins.length === 0 || forceStats) {
      d.mins = r.mins;
    }
    if (forceStats || d.pts === 0) {
      d.pts = r.pts;
      d.reb = r.reb;
      d.asts = r.ast;
      d.stl = r.stl;
      d.blk = r.blk;
    }
    if (d.scoreCount <= 0 && r.scoreCount > 0) {
      d.scoreAvg = r.scoreAvg;
      d.scoreCount = r.scoreCount;
    }
    if (r.comment.length > 0) {
      const c: PlayerScoreComment = new PlayerScoreComment();
      c.content = r.comment;
      c.userName = r.commentUser;
      c.timeText = r.commentTime;
      c.location = r.commentLocation;
      c.lightCount = r.commentLights;
      c.score = r.commentStar > 0 ? r.commentStar * 2 : 0;
      this.rosterHotComment = c;
    }
  }

  private findSubject(subs: PlayerScoreSubject[]): PlayerScoreSubject | null {
    for (const s of subs) {
      if (s.playerId === this.playerId) {
        return s;
      }
    }
    for (const s of subs) {
      if (s.name.length > 0 && (s.name === this.detail.playerName || s.name === this.fallbackName)) {
        return s;
      }
    }
    return null;
  }

  /** 合并评分主体数据：拿到 itemNo 后立刻并发拉评论，无需等待名单/SSR */
  private applySubjects(subs: PlayerScoreSubject[]): void {
    const hit: PlayerScoreSubject | null = this.findSubject(subs);
    if (hit === null) {
      return;
    }
    const prevItemNo: string = this.itemNo;
    this.itemNo = hit.itemNo;
    const d: PlayerScoreDetail = this.copyDetail(this.detail);
    d.hasSubject = true;
    d.subjectNo = hit.itemNo;
    if (hit.scorePersonCount > 0 || d.scoreCount <= 0) {
      d.scoreAvg = hit.scoreAvg;
      d.scoreCount = hit.scorePersonCount;
    }
    const bs: ScoreBucket[] = hit.buckets ?? [];
    let bSum: number = 0;
    for (const b of bs) {
      bSum += b.count;
    }
    if (bs.length > 0 && bSum > 0) {
      d.buckets = bs;
    }
    if (hit.bgColor.length > 0) {
      d.bgColor = hit.bgColor;
    }
    if (hit.teamLogo.length > 0) {
      d.teamLogo = hit.teamLogo;
    }
    if (hit.desc.length > 0) {
      d.desc = hit.desc;
    }
    if (hit.photo.length > 0) {
      d.photo = hit.photo;
    }
    if (d.mins.length === 0) {
      d.mins = hit.mins;
    }
    if (d.plusMinus.length === 0) {
      d.plusMinus = hit.plusMinus;
    }
    if (d.homeTeamName.length === 0) {
      d.homeTeamName = hit.homeTeamName;
    }
    if (d.awayTeamName.length === 0) {
      d.awayTeamName = hit.awayTeamName;
    }
    if (d.homeScore.length === 0 && hit.homeScore.length > 0) {
      d.homeScore = hit.homeScore;
    }
    if (d.awayScore.length === 0 && hit.awayScore.length > 0) {
      d.awayScore = hit.awayScore;
    }
    if (d.homeLogo.length === 0 && hit.homeLogo.length > 0) {
      d.homeLogo = hit.homeLogo;
    }
    if (d.awayLogo.length === 0 && hit.awayLogo.length > 0) {
      d.awayLogo = hit.awayLogo;
    }
    if (d.matchDateText.length === 0) {
      d.matchDateText = hit.matchDateText;
    }
    this.detail = d;

    if (!this.commentsStarted || prevItemNo !== this.itemNo) {
      this.commentsStarted = true;
      this.loadComments(true);
    }
  }

  /** 渐进式加载：资料卡立即展示；主体与名单并行各自回填，互不阻塞；仅主体缺失时才回退拉 SSR */
  private load(): void {
    if (this.isEsports()) {
      this.loadEsportsSubject();
      return;
    }
    const subsP: Promise<PlayerScoreSubject[]> = NbaApi.getMatchScoreSubjects(this.matchId, this.league, getContext(this));
    const rosterP: Promise<PlayerScoreRow[]> = this.getRosterRows();

    this.rosterReadyP = rosterP
      .then((rows: PlayerScoreRow[]): void => {
        const d: PlayerScoreDetail = this.copyDetail(this.detail);
        for (const r of rows) {
          if (r.playerId === this.playerId) {
            this.applyRosterRowToDetail(d, r, !this.hasParamRow);
            break;
          }
        }
        this.detail = d;
      })
      .catch((): void => {});

    subsP
      .then((subs: PlayerScoreSubject[]): void => {
        this.subjLoaded = true;
        this.applySubjects(subs);
        if (this.itemNo.length === 0) {
          // 主体定位成功但该球员不在其中（或主体为空）：等名单兜底热评就绪后展示降级评论，并补 SSR 分布
          this.rosterReadyP.then((): void => {
            if (!this.commentsStarted) {
              this.commentsStarted = true;
              this.loadComments(true);
            }
            this.fillFromSsrFallback();
          });
        }
      })
      .catch((): void => {
        this.subjLoaded = true;
        this.rosterReadyP.then((): void => {
          if (!this.commentsStarted) {
            this.commentsStarted = true;
            this.loadComments(true);
          }
          this.fillFromSsrFallback();
        });
      });
  }

  /** 电竞评分主体后台补齐：拉取该选手节点的 2~10 分分布、评分人数与头像等合并到资料卡 */
  private async loadEsportsSubject(): Promise<void> {
    if (this.subjectBizType.length === 0 || this.esportsSubjectNo.length === 0) {
      return;
    }
    try {
      const s: PlayerScoreSubject = await LolApi.getPlayerSubject(this.subjectBizType, this.esportsSubjectNo);
      s.playerId = this.playerId;
      if (s.itemNo.length > 0) {
        this.applySubjects([s]);
      }
    } catch (e) {
    }
  }

  /** 仅在评分主体不可用时的后台兜底：拉 m 站 SSR 分布与分数，非阻塞 */
  private async fillFromSsrFallback(): Promise<void> {
    try {
      const ssr: PlayerScoreDetail = await NbaApi.getPlayerScoreDetail(this.matchId, this.playerId);
      if (this.itemNo.length > 0) {
        // 期间评论已启动，不需要覆盖主体数据
        return;
      }
      const d: PlayerScoreDetail = this.copyDetail(this.detail);
      if (d.scoreCount <= 0 && ssr.scoreCount > 0) {
        d.scoreAvg = ssr.scoreAvg;
        d.scoreCount = ssr.scoreCount;
      }
      if (d.buckets.length === 0 && ssr.buckets.length > 0) {
        d.buckets = ssr.buckets;
      }
      if (d.plusMinus.length === 0) {
        d.plusMinus = ssr.plusMinus;
      }
      this.detail = d;
    } catch (e) {
    }
  }

  private async getRosterRows(): Promise<PlayerScoreRow[]> {
    if (this.rosterRows !== null) {
      return this.rosterRows;
    }
    if (this.teamId.length === 0) {
      return [];
    }
    const rows: PlayerScoreRow[] = await NbaApi.getMatchScores(this.matchId, this.teamId);
    this.rosterRows = rows;
    return rows;
  }

  private subjectItemNoEmpty(): boolean {
    return this.itemNo.length === 0;
  }

  private commentDedupKey(c: PlayerScoreComment): string {
    if (c.commentId.length > 0) {
      return `id_${c.commentId}`;
    }
    return `c_${c.content}_${c.publishTimeMs}`;
  }

  /** 按「先到先得」原则过滤出未在整版信息流里出现过的评论，并登记进全局去重集合 */
  private takeNewComments(list: PlayerScoreComment[]): PlayerScoreComment[] {
    const out: PlayerScoreComment[] = [];
    for (const c of list) {
      if (c.content.length === 0 && c.images.length === 0) {
        continue;
      }
      const k: string = this.commentDedupKey(c);
      if (!this.seenCommentIds.has(k)) {
        this.seenCommentIds.add(k);
        out.push(c);
      }
    }
    return out;
  }

  /** 把「最亮 → 最晚 → 最早」拼成一条连续的扁平行序列（含轻分隔带与状态行，索引稳定） */
  private rebuildFeedRows(): void {
    const rows: CommentFeedRow[] = [];
    // 1. 最亮
    if (this.hotList.length > 0) {
      for (let i = 0; i < this.hotList.length; i++) {
        const r: CommentFeedRow = new CommentFeedRow();
        r.key = `h_${this.commentDedupKey(this.hotList[i])}`;
        r.kind = 0;
        r.section = ORDER_HOT;
        r.comment = this.hotList[i];
        r.showDivider = i < this.hotList.length - 1;
        rows.push(r);
      }
    } else if (this.commentsState === LoadState.Error) {
      const r: CommentFeedRow = new CommentFeedRow();
      r.key = 'hot_error';
      r.kind = 4;
      r.section = ORDER_HOT;
      r.label = '评论加载失败，点击重试';
      rows.push(r);
    } else {
      const r: CommentFeedRow = new CommentFeedRow();
      r.key = 'hot_empty';
      r.kind = 2;
      r.section = ORDER_HOT;
      r.label = this.commentsState === LoadState.Loading ? '评论加载中…' : '暂无评论';
      rows.push(r);
    }

    if (!this.subjectItemNoEmpty()) {
      // 2. 最晚段分隔带（高度与吸顶栏一致，点「最晚」跳转时正好垫在吸顶栏下方）
      const divL: CommentFeedRow = new CommentFeedRow();
      divL.key = 'div_latest';
      divL.kind = 1;
      divL.section = ORDER_LATEST;
      divL.label = '最新评论';
      divL.hint = '按时间从新到旧';
      rows.push(divL);

      if (this.latestList.length > 0) {
        for (let i = 0; i < this.latestList.length; i++) {
          const r: CommentFeedRow = new CommentFeedRow();
          r.key = `l_${this.commentDedupKey(this.latestList[i])}`;
          r.kind = 0;
          r.section = ORDER_LATEST;
          r.comment = this.latestList[i];
          r.showDivider = i < this.latestList.length - 1;
          rows.push(r);
        }
      } else {
        const r: CommentFeedRow = new CommentFeedRow();
        r.key = 'latest_empty';
        r.kind = 2;
        r.section = ORDER_LATEST;
        r.label = this.latestHasMore ? '最新评论加载中…' : '暂无最新评论';
        r.showDivider = true;
        rows.push(r);
      }

      // 3. 最早段分隔带
      const divE: CommentFeedRow = new CommentFeedRow();
      divE.key = 'div_early';
      divE.kind = 1;
      divE.section = ORDER_EARLY;
      divE.label = '最早评论';
      divE.hint = '按时间从旧到新';
      rows.push(divE);

      if (this.earlyList.length > 0) {
        for (let i = 0; i < this.earlyList.length; i++) {
          const r: CommentFeedRow = new CommentFeedRow();
          r.key = `e_${this.commentDedupKey(this.earlyList[i])}`;
          r.kind = 0;
          r.section = ORDER_EARLY;
          r.comment = this.earlyList[i];
          r.showDivider = i < this.earlyList.length - 1;
          rows.push(r);
        }
      } else if (this.earlyHasMore) {
        const r: CommentFeedRow = new CommentFeedRow();
        r.key = 'early_loading';
        r.kind = 2;
        r.section = ORDER_EARLY;
        r.label = '更早评论加载中…';
        rows.push(r);
      }

      // 底部状态行（底部继续下滑自动续「最早」段）
      const foot: CommentFeedRow = new CommentFeedRow();
      foot.key = 'feed_footer';
      foot.kind = 3;
      foot.section = ORDER_EARLY;
      foot.label = this.earlyLoading ? '正在加载更早评论…' : (this.earlyHasMore ? '下滑加载更早评论' : '已经到底啦');
      rows.push(foot);
    }

    this.feedRows = rows;
  }

  private rebuildSeenIdsFromLists(): void {
    this.seenCommentIds.clear();
    const all: PlayerScoreComment[] = this.hotList.concat(this.latestList).concat(this.earlyList);
    for (const c of all) {
      this.seenCommentIds.add(this.commentDedupKey(c));
    }
  }

  /** 保存当前评论流与游标到会话快照，方便二次进入同球员秒开 */
  private saveSnapshot(): void {
    if (this.itemNo.length === 0) {
      return;
    }
    if (PlayerScoreDetailPage.commentSnapshots.size > 24) {
      PlayerScoreDetailPage.commentSnapshots.clear();
    }
    const s: PlayerCommentSnapshot = new PlayerCommentSnapshot();
    s.hot = this.hotList.slice();
    s.latest = this.latestList.slice();
    s.latestCursor = this.latestCursor;
    s.latestHasMore = this.latestHasMore;
    s.latestPage = this.latestPage;
    s.early = this.earlyList.slice();
    s.earlyCursor = this.earlyCursor;
    s.earlyHasMore = this.earlyHasMore;
    s.commentTotal = this.commentTotal;
    s.ts = Date.now();
    PlayerScoreDetailPage.commentSnapshots.set(`${this.subjectBizType}_${this.itemNo}`, s);
  }

  /** 从快照恢复评论流（立即渲染，无 loading 闪烁） */
  private restoreSnapshot(s: PlayerCommentSnapshot): void {
    this.hotList = s.hot.slice();
    this.latestList = s.latest.slice();
    this.latestCursor = s.latestCursor;
    this.latestHasMore = s.latestHasMore;
    this.latestPage = s.latestPage;
    this.earlyList = s.early.slice();
    this.earlyCursor = s.earlyCursor;
    this.earlyHasMore = s.earlyHasMore;
    this.commentTotal = s.commentTotal;
    this.latestLoading = false;
    this.earlyLoading = false;
    this.latestSeenCursors.clear();
    this.earlySeenCursors.clear();
    this.rebuildSeenIdsFromLists();
    this.commentsState = (this.hotList.length + this.latestList.length + this.earlyList.length) > 0 ?
      LoadState.Ready : LoadState.Empty;
    this.rebuildFeedRows();
  }

  /** 加载评论：有快照先秒开并后台静默刷新；无快照并行拉取 最亮全量 + 最晚第1页 + 最早第1页 */
  private async loadComments(reload: boolean): Promise<void> {
    if (!reload) {
      this.loadMoreEarly();
      return;
    }
    if (this.subjectItemNoEmpty()) {
      // 降级：旧体系无评分主体时仅展示 roster 单条热评
      const fb: PlayerScoreComment[] = [];
      if (this.rosterHotComment !== null) {
        fb.push(this.rosterHotComment);
      }
      this.hotList = fb;
      this.latestList = [];
      this.earlyList = [];
      this.commentTotal = fb.length;
      this.latestHasMore = false;
      this.earlyHasMore = false;
      this.commentsState = fb.length > 0 ? LoadState.Ready : LoadState.Empty;
      this.rebuildFeedRows();
      return;
    }

    const snap: PlayerCommentSnapshot | undefined = PlayerScoreDetailPage.commentSnapshots.get(`${this.subjectBizType}_${this.itemNo}`);
    const hasFreshSnap: boolean = snap !== undefined && (Date.now() - snap.ts) < PlayerScoreDetailPage.SNAPSHOT_TTL_MS;
    const seq: number = ++this.loadSeq;
    this.latestSeenCursors.clear();
    this.earlySeenCursors.clear();

    if (hasFreshSnap && snap !== undefined) {
      // 先渲染快照（包括分页游标），再后台静默刷新首屏三段
      this.restoreSnapshot(snap);
      const hotP: Promise<PlayerScoreComment[] | null> = NbaApi.getPlayerHotComments(this.itemNo, this.subjectBizType)
        .catch((): PlayerScoreComment[] | null => null);
      const latestP: Promise<PlayerCommentPage | null> = NbaApi.getPlayerComments(this.itemNo, ORDER_LATEST, '', this.subjectBizType)
        .catch((): PlayerCommentPage | null => null);
      const earlyP: Promise<PlayerCommentPage | null> = NbaApi.getPlayerComments(this.itemNo, ORDER_EARLY, '', this.subjectBizType)
        .catch((): PlayerCommentPage | null => null);
      const fresh = await Promise.all([hotP, latestP, earlyP]);
      if (seq !== this.loadSeq) {
        return;
      }
      const hotRes: PlayerScoreComment[] | null = fresh[0] as PlayerScoreComment[] | null;
      const latestRes: PlayerCommentPage | null = fresh[1] as PlayerCommentPage | null;
      const earlyRes: PlayerCommentPage | null = fresh[2] as PlayerCommentPage | null;
      if (hotRes !== null || latestRes !== null || earlyRes !== null) {
        this.seenCommentIds.clear();
        this.hotList = this.takeNewComments(hotRes ?? this.hotList);
        this.latestList = this.takeNewComments(latestRes?.list ?? this.latestList);
        this.latestCursor = latestRes?.cursor ?? this.latestCursor;
        this.latestPage = latestRes !== null ? 1 : this.latestPage;
        this.latestHasMore = latestRes !== null ? ((latestRes.hasMore && this.latestCursor.length > 0)) : this.latestHasMore;
        this.earlyList = this.takeNewComments(earlyRes?.list ?? this.earlyList);
        this.earlyCursor = earlyRes?.cursor ?? this.earlyCursor;
        this.earlyHasMore = earlyRes !== null ? ((earlyRes.hasMore && this.earlyCursor.length > 0)) : this.earlyHasMore;
        this.commentTotal = (latestRes?.commentCount ?? 0) > 0 ? (latestRes?.commentCount ?? 0) : this.commentTotal;
        this.commentsState = LoadState.Ready;
        this.rebuildFeedRows();
        this.saveSnapshot();
      }
      return;
    }

    this.seenCommentIds.clear();
    this.latestCursor = '';
    this.earlyCursor = '';
    this.latestPage = 0;
    this.latestHasMore = true;
    this.earlyHasMore = true;
    this.latestLoading = true;
    this.earlyLoading = true;
    this.activeOrder = ORDER_HOT;
    this.showStickyHeader = false;
    this.commentsState = LoadState.Loading;
    this.rebuildFeedRows();

    const hotP: Promise<PlayerScoreComment[] | null> = NbaApi.getPlayerHotComments(this.itemNo, this.subjectBizType)
      .catch((): PlayerScoreComment[] | null => null);
    const latestP: Promise<PlayerCommentPage | null> = NbaApi.getPlayerComments(this.itemNo, ORDER_LATEST, '', this.subjectBizType)
      .catch((): PlayerCommentPage | null => null);
    const earlyP: Promise<PlayerCommentPage | null> = NbaApi.getPlayerComments(this.itemNo, ORDER_EARLY, '', this.subjectBizType)
      .catch((): PlayerCommentPage | null => null);
    const res = await Promise.all([hotP, latestP, earlyP]);
    if (seq !== this.loadSeq) {
      return;
    }
    const hotRes: PlayerScoreComment[] | null = res[0] as PlayerScoreComment[] | null;
    const latestRes: PlayerCommentPage | null = res[1] as PlayerCommentPage | null;
    const earlyRes: PlayerCommentPage | null = res[2] as PlayerCommentPage | null;

    if (hotRes === null && latestRes === null && earlyRes === null) {
      this.latestLoading = false;
      this.earlyLoading = false;
      this.commentsState = LoadState.Error;
      this.rebuildFeedRows();
      return;
    }

    this.hotList = this.takeNewComments(hotRes ?? []);
    this.latestList = this.takeNewComments(latestRes?.list ?? []);
    this.latestCursor = latestRes?.cursor ?? '';
    this.latestPage = latestRes !== null ? 1 : 0;
    this.latestHasMore = (latestRes?.hasMore ?? false) && this.latestCursor.length > 0;
    this.earlyList = this.takeNewComments(earlyRes?.list ?? []);
    this.earlyCursor = earlyRes?.cursor ?? '';
    this.earlyHasMore = (earlyRes?.hasMore ?? false) && this.earlyCursor.length > 0;
    this.commentTotal = (latestRes?.commentCount ?? 0) > 0 ?
      (latestRes?.commentCount ?? 0) : this.hotList.length;

    this.latestLoading = false;
    this.earlyLoading = false;
    this.commentsState =
      (this.hotList.length + this.latestList.length + this.earlyList.length) > 0 ? LoadState.Ready : LoadState.Empty;
    this.rebuildFeedRows();
    this.saveSnapshot();

    // 预取第二页最晚（凑约 20 条），往下滚时最亮 → 最晚衔接更自然
    this.loadMoreLatest();
  }

  /** 最晚段追加下一页（自动触发，无点击按钮） */
  private async loadMoreLatest(): Promise<void> {
    if (this.subjectItemNoEmpty() || this.latestLoading || !this.latestHasMore ||
      this.commentsState !== LoadState.Ready) {
      return;
    }
    const useCursor: string = this.latestCursor;
    if (useCursor.length > 0) {
      if (this.latestSeenCursors.has(useCursor)) {
        this.latestHasMore = false;
        this.rebuildFeedRows();
        return;
      }
      this.latestSeenCursors.add(useCursor);
    }
    const seq: number = this.loadSeq;
    this.latestLoading = true;
    try {
      const page: PlayerCommentPage = await NbaApi.getPlayerComments(this.itemNo, ORDER_LATEST, useCursor, this.subjectBizType);
      if (seq !== this.loadSeq) {
        return;
      }
      const fresh: PlayerScoreComment[] = this.takeNewComments(page.list);
      this.latestList = this.latestList.concat(fresh);
      this.latestPage = this.latestPage + 1;
      this.commentTotal = page.commentCount > 0 ? page.commentCount : this.commentTotal;
      this.latestHasMore = page.hasMore && page.cursor.length > 0;
      this.latestCursor = page.cursor;
      this.saveSnapshot();
    } catch (e) {
      // 失败保持 hasMore，后续滚动可重试
    } finally {
      if (seq === this.loadSeq) {
        this.latestLoading = false;
        this.rebuildFeedRows();
      }
    }
  }

  /** 最早段追加下一页（信息流底部自然上拉加载） */
  private async loadMoreEarly(): Promise<void> {
    if (this.subjectItemNoEmpty() || this.earlyLoading || !this.earlyHasMore ||
      this.commentsState !== LoadState.Ready) {
      return;
    }
    const useCursor: string = this.earlyCursor;
    if (useCursor.length > 0) {
      if (this.earlySeenCursors.has(useCursor)) {
        this.earlyHasMore = false;
        this.rebuildFeedRows();
        return;
      }
      this.earlySeenCursors.add(useCursor);
    }
    const seq: number = this.loadSeq;
    this.earlyLoading = true;
    this.rebuildFeedRows();
    try {
      const page: PlayerCommentPage = await NbaApi.getPlayerComments(this.itemNo, ORDER_EARLY, useCursor, this.subjectBizType);
      if (seq !== this.loadSeq) {
        return;
      }
      const fresh: PlayerScoreComment[] = this.takeNewComments(page.list);
      // 若服务端返回非空但全部被上方「最亮/最晚」去重掉，说明两段已汇合，停止继续空翻页
      const fullyDuplicated: boolean = page.list.length > 0 && fresh.length === 0;
      this.earlyList = this.earlyList.concat(fresh);
      this.earlyCursor = page.cursor;
      this.earlyHasMore = page.hasMore && page.cursor.length > 0 &&
        page.list.length > 0 && !fullyDuplicated;
      this.commentTotal = page.commentCount > 0 ? page.commentCount : this.commentTotal;
      this.saveSnapshot();
    } catch (e) {
      // 失败保持 hasMore，后续触底可重试
    } finally {
      if (seq === this.loadSeq) {
        this.earlyLoading = false;
        this.rebuildFeedRows();
      }
    }
  }

  /**
   * 点击「最亮 / 最晚 / 最早」切换按钮：
   * 保留统一信息流不重建数据，仅平滑滚动到对应段落起点并立即高亮按钮。
   */
  private switchOrder(o: string): void {
    this.activeOrder = o;
    this.scrollSpyMutedUntil = Date.now() + 650;
    let idx: number = 1;
    if (o !== ORDER_HOT) {
      for (let i = 0; i < this.feedRows.length; i++) {
        if (this.feedRows[i].kind === 1 && this.feedRows[i].section === o) {
          // List 第 0 项为资料卡，第 1 项为评论标题栏，feedRows 从第 2 项开始
          idx = 2 + i;
          break;
        }
      }
    }
    try {
      this.mainScroller.scrollToIndex(idx, true, ScrollAlign.START);
    } catch (e) {
    }
  }

  /**
   * 滚动联动：根据首个/次个可见行所属段落更新「最亮/最晚/最早」高亮；
   * 评论标题栏滑出后显示吸顶切换栏；在最晚段接近段尾时自动续页最晚。
   */
  private onFeedScrollIndex(start: number, end: number): void {
    const sticky: boolean = start >= 2 && this.feedRows.length > 0;
    if (sticky !== this.showStickyHeader) {
      this.showStickyHeader = sticky;
    }

    if (Date.now() >= this.scrollSpyMutedUntil) {
      let nextOrder: string = ORDER_HOT;
      if (start >= 2) {
        const feedIdx: number = start + 1 - 2;
        if (feedIdx >= 0 && feedIdx < this.feedRows.length) {
          nextOrder = this.feedRows[feedIdx].section;
        } else {
          nextOrder = ORDER_EARLY;
        }
      }
      if (nextOrder !== this.activeOrder) {
        this.activeOrder = nextOrder;
      }
    }

    if (this.activeOrder === ORDER_LATEST && this.latestHasMore &&
      !this.latestLoading && this.latestPage < LATEST_AUTO_MAX_PAGES) {
      // 找到最晚段最后一行（最早分隔带的前一行）对应的 List 索引
      let earlyDivFeedIdx: number = -1;
      for (let i = 0; i < this.feedRows.length; i++) {
        if (this.feedRows[i].kind === 1 && this.feedRows[i].section === ORDER_EARLY) {
          earlyDivFeedIdx = i;
          break;
        }
      }
      if (earlyDivFeedIdx > 0) {
        const latestEndListIdx: number = 2 + earlyDivFeedIdx - 1;
        if (end >= latestEndListIdx - 3) {
          this.loadMoreLatest();
        }
      }
    }
  }

  private openProfile(): void {
    if (this.isEsports()) {
      return;
    }
    this.pageStack.pushPathByName(RouteName.PLAYER_PROFILE, `${this.playerId}||${this.league}`);
  }

  private openOfficialScorePage(): void {
    if (this.isEsports()) {
      const itemNo: string = this.itemNo.length > 0 ? this.itemNo : this.esportsSubjectNo;
      const u: string =
        `https://m.hupu.com/score/detail.html?outBizType=${this.subjectBizType}&outBizNo=${itemNo}`;
      this.pageStack.pushPathByName(RouteName.LIVE_WEB, `${u}||虎扑评分`);
      return;
    }
    const u: string = `https://m.hupu.com/basketball-player-score?id=${this.playerId}&matchId=${this.matchId}&role=player`;
    this.pageStack.pushPathByName(RouteName.LIVE_WEB, `${u}||球员评分`);
  }

  private resColorHex(res: Resource, fallback: string): string {
    try {
      const v: number = getContext(this).resourceManager.getColorSync(res.id) >>> 0;
      return `#${('00000' + (v & 0xFFFFFF).toString(16)).slice(-6)}`;
    } catch (e) {
      return fallback;
    }
  }

  private bandStartColor(): string {
    const c: string = this.detail.bgColor;
    if (c.length === 7) {
      return c;
    }
    return '#5B7188';
  }

  private bandColors(): [ResourceColor, number][] {
    return [[this.bandStartColor(), 0], [this.resColorHex($r('app.color.bg_page'), '#1D1F23'), 1]];
  }

  private scoreCountLabel(): string {
    const n: number = this.detail.scoreCount;
    if (n <= 0) {
      return '';
    }
    if (n >= 10000) {
      return `${(n / 10000).toFixed(1)}万`;
    }
    return `${n}`;
  }

  private distRows(): DistRowData[] {
    const map: Map<number, number> = new Map();
    let total: number = 0;
    for (const b of this.detail.buckets) {
      map.set(b.score, b.count);
      total += b.count;
    }
    const out: DistRowData[] = [];
    const starsArr: number[] = [5, 4, 3, 2, 1];
    for (const st of starsArr) {
      const cnt: number = map.get(st * 2) ?? 0;
      const pct: number = total > 0 ? Math.round(cnt * 1000 / total) / 10 : 0;
      out.push({ stars: st, pct: pct, key: `dist_${st}` });
    }
    return out;
  }

  @Builder
  Stat7(label: string, value: string) {
    Column({ space: 5 }) {
      Text(value.length > 0 ? value : '—')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      Text(label)
        .fontSize(11)
        .fontColor($r('app.color.text_secondary'))
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  MainInfoCard() {
    Column() {
      // 姓名 + 队徽行 + 左侧球员半身照（官方结构）
      Row({ space: 14 }) {
        if (this.detail.photo.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: this.detail.photo,
              objectFit: ImageFit.Contain
            }
          })
            .width(100)
            .height(114)
        } else {
          Column()
            .width(100)
            .height(114)
            .backgroundColor($r('app.color.tag_bg'))
            .borderRadius(8)
        }

        Column({ space: 8 }) {
          Row({ space: 6 }) {
            if (this.detail.teamLogo.length > 0) {
              ImageKnifeComponent({
                imageKnifeOption: {
                  loadSrc: this.detail.teamLogo,
                  objectFit: ImageFit.Contain
                }
              })
                .width(20)
                .height(20)
            }
            Text(this.detail.playerName.length > 0 ? this.detail.playerName : this.fallbackName)
              .fontSize(18)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            if (!this.isEsports()) {
              Text('›')
                .fontSize(20)
                .fontColor($r('app.color.text_tertiary'))
            }
          }
          .width('100%')
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openProfile();
          })

          Row({ space: 8 }) {
            if (this.detail.position.length > 0) {
              Text(this.detail.position)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            if (this.detail.number.length > 0) {
              Text(`${this.detail.number}号`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
          }

          if (this.detail.desc.length > 0) {
            Text(this.detail.desc)
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .alignSelf(ItemAlign.Start)
        .margin({ top: 6 })
      }
      .width('100%')
      .alignItems(VerticalAlign.Bottom)

      // 官方 7 列数据条（仅篮球展示；电竞选手不展示 0分0板0助）
      if (!this.isEsports()) {
        Row() {
          this.Stat7('时间', this.detail.mins)
          this.Stat7('得分', `${this.detail.pts}`)
          this.Stat7('篮板', `${this.detail.reb}`)
          this.Stat7('助攻', `${this.detail.asts}`)
          this.Stat7('抢断', `${this.detail.stl}`)
          this.Stat7('盖帽', `${this.detail.blk}`)
          this.Stat7('+/-', this.detail.plusMinus)
        }
        .width('100%')
        .margin({ top: 8 })
      }

      // 虎扑评分卡片（紧凑版对齐官方：整卡约 138vp 高，分布行距 10vp、细条 3vp）
      Column({ space: 14 }) {
        Row() {
          Text('虎扑评分')
            .fontSize(14)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.score_blue'))
          Text('®')
            .fontSize(9)
            .fontColor($r('app.color.score_blue'))
            .margin({ left: 2 })
          Blank()
          Text('分布')
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
        }
        .width('100%')
        .height(20)
        .alignItems(VerticalAlign.Center)

        Row({ space: 10 }) {
          // 左侧分数与人数（垂直居中于 5 行分布条）
          Column({ space: 3 }) {
            Text(this.detail.scoreAvg > 0 ? this.detail.scoreAvg.toFixed(1) : '—')
              .fontSize(25)
              .lineHeight(29)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.score_blue'))
            Text(this.detail.scoreCount > 0 ? `${this.scoreCountLabel()} JRs评分` : '暂无评分')
              .fontSize(9)
              .lineHeight(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
          }
          .width(80)
          .alignItems(HorizontalAlign.Start)
          .padding({ left: 8 })

          // 右侧 5 行分布：紧凑星标金字塔（右对齐）+ 3vp 细条 + 小号百分比，行距 10vp
          Column() {
            ForEach(this.distRows(), (row: DistRowData) => {
              Row() {
                Text('★'.repeat(row.stars))
                  .fontSize(7.5)
                  .lineHeight(10)
                  .fontColor($r('app.color.score_blue'))
                  .width(37)
                  .textAlign(TextAlign.End)
                  .margin({ right: 9 })

                Stack({ alignContent: Alignment.Start }) {
                  Row()
                    .width('100%')
                    .height(3)
                    .borderRadius(1.5)
                    .backgroundColor($r('app.color.score_bar_track'))
                  Row()
                    .width(`${row.pct}%`)
                    .height(3)
                    .borderRadius(1.5)
                    .backgroundColor($r('app.color.score_blue'))
                    .constraintSize({ minWidth: row.pct > 0 ? 3 : 0 })
                }
                .layoutWeight(1)
                .height(3)
                .margin({ right: 6 })

                Text(`${row.pct.toFixed(1)}%`)
                  .fontSize(9)
                  .lineHeight(11)
                  .fontColor($r('app.color.text_secondary'))
                  .width(30)
                  .textAlign(TextAlign.End)
              }
              .width('100%')
              .height(10)
              .alignItems(VerticalAlign.Center)
            }, (row: DistRowData) => row.key)
          }
          .layoutWeight(1)
        }
        .width('100%')
        .height(50)
        .alignItems(VerticalAlign.Center)

        // 底部立即评分（跳转官方评分页打分）：星标中心距 32vp 对齐官方
        Row() {
          Text('立即评分')
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
          Blank()
          Row({ space: 11 }) {
            ForEach([1, 2, 3, 4, 5], (i: number) => {
              Text('★')
                .fontSize(21)
                .fontColor($r('app.color.text_tertiary'))
            }, (i: number) => `gstar_${i}`)
          }
          .margin({ right: 2 })
        }
        .width('100%')
        .height(24)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.openOfficialScorePage();
        })
      }
      .width('100%')
      .padding({ top: 10, bottom: 6, left: 16, right: 14 })
      .backgroundColor($r('app.color.score_card_bg'))
      .borderRadius(Radius.md)
      .margin({ top: 12 })
    }
    .width('100%')
    .padding({ top: 12, left: 14, right: 14, bottom: 14 })
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius({ topLeft: 16, topRight: 16 })
  }

  @Builder
  OrderTab(label: string, value: string) {
    Text(label)
      .fontSize(12)
      .fontWeight(this.activeOrder === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.activeOrder === value ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      .textAlign(TextAlign.Center)
      .padding({ left: 12, right: 12, top: 5, bottom: 5 })
      .backgroundColor(this.activeOrder === value ? $r('app.color.seg_active_bg') : Color.Transparent)
      .borderRadius(3)
      .onClick(() => {
        this.switchOrder(value);
      })
  }

  /** 评论切换栏：既作为流内标题行（List 第 1 项），也作为滑出后的吸顶覆盖栏复用 */
  @Builder
  CommentHeaderBar() {
    Row() {
      Row({ space: 4 }) {
        Text('评论')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        if (this.commentTotal > 0) {
          Text(`/${compactCount(this.commentTotal)}`)
            .fontSize(14)
            .fontColor($r('app.color.text_secondary'))
        }
      }
      .alignItems(VerticalAlign.Center)

      Blank()

      Row() {
        this.OrderTab('最亮', ORDER_HOT)
        this.OrderTab('最晚', ORDER_LATEST)
        this.OrderTab('最早', ORDER_EARLY)
      }
      .padding(2)
      .backgroundColor($r('app.color.seg_track_bg'))
      .borderRadius(4)
    }
    .width('100%')
    .height(COMMENT_BAR_H)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 分段分隔带：与切换栏同高（48vp），点按钮跳转时刚好位于吸顶栏正下方 */
  @Builder
  SectionDividerView(row: CommentFeedRow) {
    Column() {
      Divider().color($r('app.color.divider')).strokeWidth(0.5)
      Row() {
        Text(row.label)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text(row.hint)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)
      .padding({ left: 14, right: 14 })
    }
    .width('100%')
    .height(COMMENT_BAR_H)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  CommentFeedRowView(row: CommentFeedRow) {
    if (row.kind === 0) {
      Column() {
        ScoreCommentItem({ comment: row.comment, itemNo: this.itemNo, itemBizType: this.subjectBizType })
        if (row.showDivider) {
          Divider().color($r('app.color.divider')).strokeWidth(0.5)
        }
      }
      .width('100%')
      .padding({ left: 14, right: 14 })
      .backgroundColor($r('app.color.bg_card'))
    } else if (row.kind === 1) {
      this.SectionDividerView(row)
    } else if (row.kind === 2 || row.kind === 4) {
      Column() {
        Row({ space: 6 }) {
          if (row.label.indexOf('加载中') >= 0) {
            LoadingProgress()
              .width(14)
              .height(14)
              .color($r('app.color.text_tertiary'))
          }
          Text(row.label)
            .fontSize(13)
            .fontColor(row.kind === 4 ? $r('app.color.score_blue') : $r('app.color.text_tertiary'))
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .padding({ top: 22, bottom: 22 })
      }
      .width('100%')
      .padding({ left: 14, right: 14 })
      .backgroundColor($r('app.color.bg_card'))
      .onClick(() => {
        if (row.kind === 4) {
          this.loadComments(true);
        }
      })
    } else {
      // 底部状态行 + 署名
      Column() {
        Column() {
          Divider().color($r('app.color.divider')).strokeWidth(0.5)
          Row({ space: 6 }) {
            if (row.label.indexOf('正在加载') >= 0) {
              LoadingProgress()
                .width(14)
                .height(14)
                .color($r('app.color.text_tertiary'))
            }
            Text(row.label)
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .padding({ top: 14, bottom: 14 })
          .onClick(() => {
            if (this.earlyHasMore && !this.earlyLoading) {
              this.loadMoreEarly();
            }
          })
        }
        .width('100%')
        .padding({ left: 14, right: 14 })
        .backgroundColor($r('app.color.bg_card'))

        Text('评分来自虎扑 JRs')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 6, bottom: 24 })
      }
      .width('100%')
    }
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        // 顶部球队主题色横幅背景（随主题渐变到页面底色）
        Column()
          .width('100%')
          .height(px2vp(this.topAvoidPx) + 150)
          .linearGradient({ angle: 180, colors: this.bandColors() })

        Column() {
          // 自绘沉浸式标题栏（白字在彩色横幅上清晰可读）
          Row() {
            Row() {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(24)
                .fontColor([Color.White])
            }
            .width(40)
            .height(40)
            .borderRadius(20)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.pageStack.pop();
            })

            Row({ space: 10 }) {
              if (this.detail.homeLogo.length > 0) {
                ImageKnifeComponent({
                  imageKnifeOption: {
                    loadSrc: this.detail.homeLogo,
                    objectFit: ImageFit.Contain
                  }
                })
                  .width(24)
                  .height(24)
              }
              if (this.detail.homeScore.length > 0 || this.detail.awayScore.length > 0) {
                Text(`${this.detail.homeScore} - ${this.detail.awayScore}`)
                  .fontSize(18)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(Color.White)
              } else {
                Text('球员评分')
                  .fontSize(16)
                  .fontColor(Color.White)
              }
              if (this.detail.awayLogo.length > 0) {
                ImageKnifeComponent({
                  imageKnifeOption: {
                    loadSrc: this.detail.awayLogo,
                    objectFit: ImageFit.Contain
                  }
                })
                  .width(24)
                  .height(24)
              }
            }
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)

            Column().width(40)
          }
          .width('100%')
          .padding({ left: 8, right: 16, top: px2vp(this.topAvoidPx) + 4, bottom: 8 })
          .alignItems(VerticalAlign.Center)

          if (this.state === LoadState.Ready) {
            Stack({ alignContent: Alignment.Top }) {
              List({ scroller: this.mainScroller }) {
                ListItem() {
                  this.MainInfoCard()
                }
                .margin({ bottom: 10 })

                ListItem() {
                  this.CommentHeaderBar()
                }

                ForEach(this.feedRows, (row: CommentFeedRow) => {
                  ListItem() {
                    this.CommentFeedRowView(row)
                  }
                }, (row: CommentFeedRow) => row.key)
              }
              .width('100%')
              .height('100%')
              .scrollBar(BarState.Off)
              .edgeEffect(EdgeEffect.Spring)
              .onScrollIndex((start: number, end: number, _center: number) => {
                this.onFeedScrollIndex(start, end);
              })
              .onReachEnd(() => {
                this.loadMoreEarly();
              })
              .onTouch((e: TouchEvent) => {
                // 用户手动触摸屏幕立即恢复滚动联动（避免按钮平滑滚动中的屏蔽误伤手动滑动）
                if (e.type === TouchType.Down) {
                  this.scrollSpyMutedUntil = 0;
                }
              })

              // 评论标题栏滑出后吸顶显示，下滑切换段落时按钮高亮实时可见可点
              if (this.showStickyHeader) {
                this.CommentHeaderBar()
              }
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.state === LoadState.Loading) {
            Column() {
              LoadingProgress()
                .width(36)
                .height(36)
                .color($r('app.color.score_blue'))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else {
            Column() {
              StateView({
                state: this.state,
                message: '暂无该球员评分数据',
                onRetry: () => {
                  this.load();
                }
              })
            }
            .width('100%')
            .layoutWeight(1)
          }
        }
        .width('100%')
        .height('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.bg_page'))
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.bg_page'))
  }
}
