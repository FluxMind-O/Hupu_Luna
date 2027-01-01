import { NbaApi } from '../network/NbaApi';
import { SoccerApi } from '../network/SoccerApi';
import { LiveApi } from '../network/LiveApi';
import {
  PlayerScoreRow,
  BattleReport,
  BattleEvent,
  BattleStat,
  MatchLiveInfo,
  MatchItem,
  LiveTvEntry,
  LiveVideoEntry
} from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { compactCount } from '../views/TagChip';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { AppNavBar } from '../views/AppNavBar';

const STAR_COUNT: number = 5;

/** 跳转球员个人评分页时预带的上下文数据：详情页首帧零网络即可渲染资料卡与比分头 */
class PlayerScoreNavPayload {
  matchId: string = '';
  playerId: string = '';
  fallbackName: string = '';
  teamId: string = '';
  league: string = 'NBA';
  homeScore: string = '';
  awayScore: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  row: PlayerScoreRow = new PlayerScoreRow();
}

/** 球员评分页（比赛两队球员的 JRs 评分，对齐官方版式） */
@Component
export struct MatchScorePage {
  /** 格式："matchId||homeTeamId||awayTeamId||homeName||awayName||homeScore||awayScore||homeLogo||awayLogo||stage||leagueTitle" */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @State homeName: string = '';
  @State awayName: string = '';
  @State homeLogo: string = '';
  @State awayLogo: string = '';
  @State homeScore: string = '';
  @State awayScore: string = '';
  @State stage: string = '';
  @State leagueTitle: string = '球员评分';
  /** 比赛状态（COMPLETED / INPROGRESS / NOTSTARTED）与状态描述（节次/剩余时间） */
  @State matchStatus: string = '';
  @State statusDesc: string = '';
  private liveTimer: number = -1;
  private liveRefreshing: boolean = false;
  @State homePlayers: PlayerScoreRow[] = [];
  @State awayPlayers: PlayerScoreRow[] = [];
  @State state: LoadState = LoadState.Loading;
  @State tabSel: number = 0;
  @State teamSel: number = 0;
  @State report: BattleReport = new BattleReport();
  @State reportState: LoadState = LoadState.Loading;
  private reportLoaded: boolean = false;
  /** 直播：官方转播入口 + 官方视频流 */
  @State liveInfo: MatchLiveInfo = new MatchLiveInfo();
  @State liveState: LoadState = LoadState.Loading;
  @State liveIndex: number = 0;
  private liveLoaded: boolean = false;
  private liveController: VideoController = new VideoController();
  private matchId: string = '';
  private homeTeamId: string = '';
  private awayTeamId: string = '';

  aboutToAppear(): void {
    const parts: string[] = this.param.split('||');
    if (parts.length >= 3) {
      this.matchId = parts[0];
      this.homeTeamId = parts[1];
      this.awayTeamId = parts[2];
    }
    if (parts.length >= 7) {
      this.homeName = parts[3];
      this.awayName = parts[4];
      this.homeScore = parts[5];
      this.awayScore = parts[6];
    }
    if (parts.length >= 9) {
      this.homeLogo = parts[7];
      this.awayLogo = parts[8];
    }
    if (parts.length >= 11) {
      this.stage = parts[9];
      if (parts[10].length > 0) {
        this.leagueTitle = parts[10];
      }
    }
    if (parts.length >= 12) {
      this.matchStatus = parts[11];
    }
    if (parts.length >= 13) {
      this.statusDesc = parts[12];
    }
    this.load();
  }

  aboutToDisappear(): void {
    this.stopLivePolling();
  }

  private async load(): Promise<void> {
    this.state = LoadState.Loading;
    try {
      const pair = await Promise.all([
        NbaApi.getMatchScores(this.matchId, this.homeTeamId),
        NbaApi.getMatchScores(this.matchId, this.awayTeamId)
      ]);
      this.homePlayers = pair[0];
      this.awayPlayers = pair[1];
      // 进行中/未开始时评分可能为空或尚未生成，仍展示页面框架与实时状态
      this.state = LoadState.Ready;
      this.loadReport();
      this.startLivePolling();
      // 后台预取本场官方评分主体（含 itemNo/分布/主题色），用户点进个人评分页时直接命中缓存
      this.prefetchScoreSubjects();
    } catch (e) {
      this.state = LoadState.Error;
    }
  }

  /** 预取本场评分主体到内存与磁盘缓存（静默失败，不阻塞列表） */
  private prefetchScoreSubjects(): void {
    const lg: string = this.leaguePath() === 'cba' ? 'CBA' : 'NBA';
    NbaApi.getMatchScoreSubjects(this.matchId, lg, getContext(this)).catch(() => {});
  }

  /** 是否进行中 */
  private isLive(): boolean {
    return this.matchStatus === 'INPROGRESS' || this.matchStatus === 'STARTED';
  }

  /** 是否已结束 */
  private isCompleted(): boolean {
    return this.matchStatus === 'COMPLETED' || this.matchStatus === 'FINISHED';
  }

  /** 头部状态文案：进行中显示节次/剩余时间，已结束显示已结束 */
  private statusLine(): string {
    if (this.statusDesc.length > 0) {
      return this.statusDesc;
    }
    if (this.isLive()) {
      return '比赛进行中';
    }
    if (this.isCompleted()) {
      return '已结束';
    }
    return '未开始';
  }

  /** 空数据提示（进行中 / 未开始 / 无数据） */
  private emptyHintText(): string {
    if (this.isLive()) {
      return '比赛进行中，球员评分加载中…';
    }
    if (this.matchStatus === 'NOTSTARTED' || this.matchStatus === 'SCHEDULED') {
      return '比赛尚未开始，暂无球员评分';
    }
    return '本场暂无球员数据';
  }

  /** 进行中比赛：定时刷新比分 / 节次与球员评分 */
  private startLivePolling(): void {
    if (!this.isLive() || this.liveTimer >= 0) {
      return;
    }
    this.liveTimer = setInterval(() => {
      this.refreshLive();
    }, 15000);
  }

  private stopLivePolling(): void {
    if (this.liveTimer >= 0) {
      clearInterval(this.liveTimer);
      this.liveTimer = -1;
    }
  }

  private async refreshLive(): Promise<void> {
    if (this.liveRefreshing || !this.isLive()) {
      return;
    }
    this.liveRefreshing = true;
    try {
      const snap: MatchItem | null = await NbaApi.getMatchSnapshot(this.matchId, this.leaguePath());
      if (snap !== null) {
        if (snap.homeScore.length > 0) {
          this.homeScore = snap.homeScore;
        }
        if (snap.awayScore.length > 0) {
          this.awayScore = snap.awayScore;
        }
        this.matchStatus = snap.status;
        if (snap.statusDesc.length > 0) {
          this.statusDesc = snap.statusDesc;
        } else if (snap.statusCn.length > 0) {
          this.statusDesc = snap.statusCn;
        }
        if (snap.stage.length > 0) {
          this.stage = snap.stage;
        }
        if (!this.isLive()) {
          this.stopLivePolling();
        }
      }
      const hp: PlayerScoreRow[] = await NbaApi.getMatchScores(this.matchId, this.homeTeamId, true);
      const ap: PlayerScoreRow[] = await NbaApi.getMatchScores(this.matchId, this.awayTeamId, true);
      if (hp.length > 0) {
        this.homePlayers = hp;
      }
      if (ap.length > 0) {
        this.awayPlayers = ap;
      }
    } catch (e) {
    }
    this.liveRefreshing = false;
  }

  /** 战报（懒加载，与评分互不影响） */
  private async loadReport(): Promise<void> {
    if (this.reportLoaded) {
      return;
    }
    this.reportLoaded = true;
    this.reportState = LoadState.Loading;
    try {
      const r: BattleReport = await SoccerApi.getBattleReport(this.matchId);
      this.report = r;
      const empty: boolean = r.content.length === 0 && r.events.length === 0 && r.stats.length === 0;
      this.reportState = empty ? LoadState.Empty : LoadState.Ready;
    } catch (e) {
      this.reportState = LoadState.Error;
    }
  }

  /** 直播信息（懒加载，与评分/战报互不影响） */
  private async loadLive(): Promise<void> {
    if (this.liveLoaded) {
      return;
    }
    this.liveLoaded = true;
    this.liveState = LoadState.Loading;
    const league: string = this.leaguePath();
    try {
      const info: MatchLiveInfo = await LiveApi.getMatchLive(this.matchId, league);
      this.liveInfo = info;
      this.liveState = info.videoList.length > 0 || info.tvList.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.liveState = LoadState.Error;
    }
  }

  /** 直播页路径联赛段（nba / cba） */
  private leaguePath(): string {
    return this.leagueTitle.toLowerCase().indexOf('cba') >= 0 ? 'cba' : 'nba';
  }

  /** 当前选中的官方直播流 */
  private currentLiveVideo(): LiveVideoEntry | null {
    if (this.liveIndex < 0 || this.liveIndex >= this.liveInfo.videoList.length) {
      return null;
    }
    return this.liveInfo.videoList[this.liveIndex];
  }

  /** 打开官方转播平台（内嵌 Web，账号与鉴权由平台自己完成） */
  private openTv(entry: LiveTvEntry): void {
    if (entry.url.length === 0) {
      return;
    }
    this.pageStack.pushPathByName(RouteName.LIVE_WEB, `${entry.url}||${entry.name}`);
  }

  private currentPlayers(): PlayerScoreRow[] {
    return this.teamSel === 0 ? this.homePlayers : this.awayPlayers;
  }

  private ratingSort(list: PlayerScoreRow[]): PlayerScoreRow[] {
    if (this.tabSel === 0) {
      return list.slice().sort((a: PlayerScoreRow, b: PlayerScoreRow): number => b.scoreAvg - a.scoreAvg);
    }
    return list.slice().sort((a: PlayerScoreRow, b: PlayerScoreRow): number => b.pts - a.pts);
  }

  private scoreColor(v: number): ResourceColor {
    if (v >= 8) {
      return $r('app.color.score_blue');
    }
    if (v >= 6) {
      return $r('app.color.score_green');
    }
    return $r('app.color.text_secondary');
  }

  private statsLine(p: PlayerScoreRow): string {
    return `${p.pts}分${p.reb}板${p.ast}助${p.stl}断${p.blk}帽`;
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

  /** 页签内空数据提示 */
  @Builder
  EmptyHint(msg: string) {
    Text(msg)
      .fontSize(13)
      .fontColor($r('app.color.text_tertiary'))
      .width('100%')
      .textAlign(TextAlign.Center)
      .padding({ top: 40, bottom: 40 })
  }

  @Builder
  ScoreHeader() {
    Row() {
      Column({ space: 6 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.homeLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(52)
          .height(52)
        Text(this.homeName)
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)

      Column({ space: 4 }) {
        if (this.stage.length > 0) {
          Text(this.stage)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
        Text(this.homeScore.length > 0 ? `${this.homeScore} - ${this.awayScore}` : 'VS')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isLive() ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
        if (this.matchStatus.length > 0) {
          Row({ space: 4 }) {
            if (this.isLive()) {
              Row()
                .width(6)
                .height(6)
                .borderRadius(3)
                .backgroundColor($r('app.color.brand_primary'))
            }
            Text(this.statusLine())
              .fontSize(11)
              .fontColor(this.isLive() ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
              .maxLines(1)
          }
          .alignItems(VerticalAlign.Center)
        }
      }
      .width(140)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 6 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.awayLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(52)
          .height(52)
        Text(this.awayName)
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  TabBar() {
    Row({ space: 22 }) {
      Column({ space: 5 }) {
        Text(this.isLive() ? '实时评分' : '虎扑评分')
          .fontSize(15)
          .fontWeight(this.tabSel === 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tabSel === 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        Row()
          .width(56)
          .height(3)
          .borderRadius(2)
          .backgroundColor(this.tabSel === 0 ? $r('app.color.brand_primary') : Color.Transparent)
      }
      .onClick(() => {
        this.tabSel = 0;
      })

      Column({ space: 5 }) {
        Text('统计')
          .fontSize(15)
          .fontWeight(this.tabSel === 1 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tabSel === 1 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        Row()
          .width(40)
          .height(3)
          .borderRadius(2)
          .backgroundColor(this.tabSel === 1 ? $r('app.color.brand_primary') : Color.Transparent)
      }
      .onClick(() => {
        this.tabSel = 1;
      })

      Column({ space: 5 }) {
        Text(this.isLive() ? '直播' : '战报')
          .fontSize(15)
          .fontWeight(this.tabSel === 2 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.tabSel === 2 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        Row()
          .width(40)
          .height(3)
          .borderRadius(2)
          .backgroundColor(this.tabSel === 2 ? $r('app.color.brand_primary') : Color.Transparent)
      }
      .onClick(() => {
        this.tabSel = 2;
        if (!this.reportLoaded) {
          this.loadReport();
        }
        if (!this.liveLoaded) {
          this.loadLive();
        }
      })
      Blank()
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 10, bottom: 8 })
  }

  @Builder
  TeamSwitch() {
    Row() {
      Row({ space: 6 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.homeLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(18)
          .height(18)
        Text(this.homeName)
          .fontSize(13)
          .fontColor(this.teamSel === 0 ? Color.White : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .height(38)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.teamSel === 0 ? $r('app.color.brand_primary') : Color.Transparent)
      .borderRadius(Radius.sm)
      .onClick(() => {
        this.teamSel = 0;
      })

      Row({ space: 6 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.awayLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(18)
          .height(18)
        Text(this.awayName)
          .fontSize(13)
          .fontColor(this.teamSel === 1 ? Color.White : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .height(38)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.teamSel === 1 ? $r('app.color.brand_primary') : Color.Transparent)
      .borderRadius(Radius.sm)
      .onClick(() => {
        this.teamSel = 1;
      })
    }
    .width('100%')
    .padding(3)
    .backgroundColor($r('app.color.tag_bg'))
    .borderRadius(Radius.sm)
  }

  @Builder
  StarsRow(v: number) {
    Row({ space: 1 }) {
      ForEach([0, 1, 2, 3, 4], (i: number) => {
        Text('★')
          .fontSize(10)
          .fontColor(i < this.filledStars(v) ? $r('app.color.comment_amber') : $r('app.color.text_tertiary'))
      }, (i: number) => `star_${i}`)
    }
  }

  @Builder
  RatingCard(p: PlayerScoreRow) {
    Column({ space: 6 }) {
      Row({ space: 10 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: p.photo,
            objectFit: ImageFit.Cover,
            border: { radius: 6 }
          }
        })
          .width(54)
          .height(54)

        Column({ space: 5 }) {
          Text(p.name)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Text(this.statsLine(p))
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 2 }) {
          this.StarsRow(p.scoreAvg)
          Text(p.scoreAvg > 0 ? p.scoreAvg.toFixed(1) : '—')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.scoreColor(p.scoreAvg))
          Text(p.scoreCount > 0 ? `${compactCount(p.scoreCount)} JRs评分` : '暂无评分')
            .fontSize(9)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (p.comment.length > 0) {
        Text(`“${p.comment}”`)
          .fontSize(12)
          .lineHeight(17)
          .fontColor($r('app.color.comment_amber'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
          .padding({ left: 64 })
      }
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      const payload: PlayerScoreNavPayload = new PlayerScoreNavPayload();
      payload.matchId = this.matchId;
      payload.playerId = p.playerId;
      payload.fallbackName = p.name;
      payload.teamId = p.teamId;
      payload.league = this.leaguePath() === 'cba' ? 'CBA' : 'NBA';
      payload.homeScore = this.homeScore;
      payload.awayScore = this.awayScore;
      payload.homeLogo = this.homeLogo;
      payload.awayLogo = this.awayLogo;
      payload.row = p;
      this.pageStack.pushPathByName(RouteName.PLAYER_SCORE, JSON.stringify(payload));
    })
  }

  @Builder
  StatsRow(p: PlayerScoreRow) {
    Row() {
      Text(p.name)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text(`${p.pts}分`)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text(`${p.reb}板`)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text(`${p.ast}助`)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text(p.fgp.length > 0 ? p.fgp : '—')
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .width(58)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 11, bottom: 11 })
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  StatsHeaderRow() {
    Row() {
      Text('球员')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .layoutWeight(1)
      Text('得分')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text('篮板')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text('助攻')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width(52)
        .textAlign(TextAlign.Center)
      Text('命中率')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width(58)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 6 })
  }

  @Builder
  ReportStatRow(s: BattleStat) {
    Row() {
      Text(s.homeVal)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width(64)
        .textAlign(TextAlign.Start)
      Text(s.name)
        .fontSize(12)
        .fontColor($r('app.color.text_tertiary'))
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
      Text(s.awayVal)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width(64)
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 9, bottom: 9 })
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  ReportEventRow(e: BattleEvent) {
    Row({ space: 10 }) {
      Text(e.time)
        .fontSize(12)
        .fontWeight(FontWeight.Bold)
        .fontColor(e.isKey ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
        .width(42)
        .textAlign(TextAlign.End)
      Text(e.title)
        .fontSize(14)
        .lineHeight(20)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
      if (e.gif.length > 0) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: e.gif,
            objectFit: ImageFit.Cover,
            border: { radius: 4 }
          }
        })
          .width(64)
          .height(42)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 10, bottom: 10 })
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 直播区标题（带状态点） */
  @Builder
  LiveTitle() {
    Row({ space: 6 }) {
      Text('直播')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
      if (this.liveInfo.matchStatus === 'INPROGRESS' || this.liveInfo.matchStatus === 'STARTED') {
        Row()
          .width(6)
          .height(6)
          .borderRadius(3)
          .backgroundColor($r('app.color.brand_primary'))
        Text('进行中')
          .fontSize(11)
          .fontColor($r('app.color.brand_primary'))
      } else if (this.liveInfo.startText.length > 0) {
        Text(this.liveInfo.startText)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      Blank()
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 14, bottom: 6 })
    .backgroundColor($r('app.color.bg_page'))
  }

  /** 官方视频流播放器（虎扑给出官方流地址时才出现） */
  @Builder
  LivePlayer() {
    Column({ space: 0 }) {
      Video({ src: this.currentLiveVideo()?.url ?? '', controller: this.liveController })
        .autoPlay(true)
        .controls(true)
        .objectFit(ImageFit.Contain)
        .width('100%')
        .aspectRatio(16 / 9)
        .backgroundColor('#000000')
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_card'))

    if (this.liveInfo.videoList.length > 1) {
      Row({ space: 8 }) {
        ForEach(this.liveInfo.videoList, (v: LiveVideoEntry, idx: number) => {
          Text(v.quality.length > 0 ? v.quality : (v.title.length > 0 ? v.title : `线路${idx + 1}`))
            .fontSize(12)
            .fontColor(this.liveIndex === idx ? Color.White : $r('app.color.text_primary'))
            .padding({ left: 12, right: 12, top: 5, bottom: 5 })
            .backgroundColor(this.liveIndex === idx ? $r('app.color.brand_primary') : $r('app.color.tag_bg'))
            .borderRadius(12)
            .onClick(() => {
              if (this.liveIndex !== idx) {
                this.liveIndex = idx;
              }
            })
        }, (v: LiveVideoEntry, idx: number) => `lv_${idx}_${v.url.length}`)
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.bg_card'))
    }
  }

  /** 官方转播平台入口行 */
  @Builder
  LiveTvRow(entry: LiveTvEntry) {
    Row({ space: 8 }) {
      Text(entry.name)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
      Text(entry.pay ? '需会员' : '免费')
        .fontSize(10)
        .fontColor(entry.pay ? $r('app.color.text_secondary') : $r('app.color.brand_primary'))
        .padding({ left: 6, right: 6, top: 1, bottom: 1 })
        .backgroundColor($r('app.color.tag_bg'))
        .borderRadius(8)
      Blank()
      Text('观看')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
      Text('›')
        .fontSize(16)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .height(48)
    .padding({ left: Spacing.lg, right: Spacing.lg })
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      this.openTv(entry);
    })
  }

  /** 战报页顶部的直播区：官方流优先，其次官方转播平台入口 */
  @Builder
  LiveSection() {
    this.LiveTitle()
    if (this.liveState === LoadState.Loading) {
      Column() {
        LoadingProgress()
          .width(24)
          .height(24)
          .color($r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ top: 16, bottom: 16 })
      .alignItems(HorizontalAlign.Center)
      .backgroundColor($r('app.color.bg_card'))
    } else if (this.liveState === LoadState.Ready) {
      if (this.liveInfo.videoList.length > 0) {
        this.LivePlayer()
      }
      if (this.liveInfo.tvList.length > 0) {
        Column() {
          ForEach(this.liveInfo.tvList, (t: LiveTvEntry, idx: number) => {
            if (idx > 0) {
              Divider().color($r('app.color.divider')).margin({ left: Spacing.lg })
            }
            this.LiveTvRow(t)
          }, (t: LiveTvEntry, idx: number) => `tv_${idx}_${t.name}`)
        }
        .width('100%')
        .backgroundColor($r('app.color.bg_card'))
      }
      Text(this.liveInfo.videoList.length > 0
        ? '直播画面由虎扑官方流提供'
        : '直播入口为官方转播平台，播放与会员权益由该平台提供')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .padding({ left: Spacing.lg, right: Spacing.lg, top: 8, bottom: 8 })
        .backgroundColor($r('app.color.bg_card'))
    } else {
      Row() {
        Text(this.liveState === LoadState.Error ? '直播信息加载失败，可下拉重试' : '本场暂无官方直播入口')
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg, top: 16, bottom: 16 })
      .backgroundColor($r('app.color.bg_card'))
    }
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: this.leagueTitle })
        if (this.state === LoadState.Ready) {
        List({ space: 0 }) {
          ListItem() {
            Column() {
              this.ScoreHeader()
            }
            .width('100%')
            .padding(Spacing.lg)
            .backgroundColor($r('app.color.bg_card'))
          }

          ListItem() {
            this.TabBar()
          }

          if (this.tabSel !== 2) {
            ListItem() {
              Column() {
                this.TeamSwitch()
              }
              .padding({ left: Spacing.lg, right: Spacing.lg, top: 4, bottom: 10 })
            }
          }

          if (this.tabSel === 0) {
            if (this.currentPlayers().length === 0) {
              ListItem() {
                this.EmptyHint(this.emptyHintText())
              }
            } else {
              ForEach(this.ratingSort(this.currentPlayers()), (p: PlayerScoreRow) => {
                ListItem() {
                  Column() {
                    this.RatingCard(p)
                    Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                  }
                }
              }, (p: PlayerScoreRow) => `rt_${p.playerId}`)
            }
          } else if (this.tabSel === 1) {
            ListItem() {
              this.StatsHeaderRow()
            }
            if (this.currentPlayers().length === 0) {
              ListItem() {
                this.EmptyHint(this.emptyHintText())
              }
            } else {
              ForEach(this.ratingSort(this.currentPlayers()), (p: PlayerScoreRow) => {
                ListItem() {
                  Column() {
                    this.StatsRow(p)
                    Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                  }
                }
              }, (p: PlayerScoreRow) => `st_${p.playerId}`)
            }
          } else {
            ListItem() {
              Column() {
                this.LiveSection()
              }
              .width('100%')
            }

            if (this.reportState === LoadState.Ready) {
              if (this.report.content.length > 0) {
                ListItem() {
                  Text(this.report.content)
                    .fontSize(15)
                    .lineHeight(24)
                    .fontColor($r('app.color.text_primary'))
                    .width('100%')
                    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 14 })
                    .backgroundColor($r('app.color.bg_card'))
                }
              }
              if (this.report.stats.length > 0) {
                ListItem() {
                  Row() {
                    Text(`${this.homeName}  vs  ${this.awayName}`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .width('100%')
                  .padding({ left: Spacing.lg, right: Spacing.lg, top: 14, bottom: 6 })
                  .backgroundColor($r('app.color.bg_page'))
                }
                ForEach(this.report.stats, (s: BattleStat, idx: number) => {
                  ListItem() {
                    Column() {
                      this.ReportStatRow(s)
                      Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                    }
                  }
                }, (s: BattleStat, idx: number) => `rs_${idx}_${s.name}`)
              }
              if (this.report.events.length > 0) {
                ListItem() {
                  Row() {
                    Text('关键事件')
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor($r('app.color.text_secondary'))
                  }
                  .width('100%')
                  .padding({ left: Spacing.lg, right: Spacing.lg, top: 14, bottom: 6 })
                  .backgroundColor($r('app.color.bg_page'))
                }
                ForEach(this.report.events, (e: BattleEvent, idx: number) => {
                  ListItem() {
                    Column() {
                      this.ReportEventRow(e)
                      Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                    }
                  }
                }, (e: BattleEvent, idx: number) => `re_${idx}_${e.title.length}`)
              }
            } else if (this.reportState === LoadState.Loading && !this.isLive()) {
              ListItem() {
                Column() {
                  LoadingProgress()
                    .width(28)
                    .height(28)
                    .color($r('app.color.text_tertiary'))
                }
                .width('100%')
                .padding({ top: 40, bottom: 40 })
                .alignItems(HorizontalAlign.Center)
              }
            } else if (this.isLive()) {
              ListItem() {
                this.EmptyHint('比赛进行中，完整战报将在赛后更新')
              }
            } else {
              ListItem() {
                this.EmptyHint('本场暂无战报数据')
              }
            }
          }

          ListItem() {
            Text('评分与评论均来自虎扑用户')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 16, bottom: 24 })
          }
        }
        .cachedCount(4)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.bg_page'))
        .scrollBar(BarState.Off)
      } else if (this.state === LoadState.Loading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color($r('app.color.text_tertiary'))
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .backgroundColor($r('app.color.bg_page'))
      } else {
        StateView({
          state: this.state,
          message: '本场暂无球员评分',
          onRetry: () => {
            this.load();
          }
        })
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg_page'))
      }
      }
    }
    .hideTitleBar(true)
    .onHidden(() => {
      this.stopLivePolling();
    })
    .onShown(() => {
      this.startLivePolling();
    })
    .backgroundColor($r('app.color.bg_page'))
  }
}
