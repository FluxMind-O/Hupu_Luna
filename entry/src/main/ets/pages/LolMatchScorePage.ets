import {
  LolApi,
  LolGameInfo,
  LolMatchNavPayload,
  LolPlayerScore,
  LolScoreRoot,
  LolStandingBoard,
  LolStandingRow
} from '../network/LolApi';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { ImageKnifeComponent } from '@ohos/imageknife';

/**
 * 英雄联盟比赛详情页（对齐官方图5、图6）：
 * 顶部：赛事简称（LCC）+ 双方队徽队名 + 阶段（单循环积分赛）与总比分（1 - 2）
 * Tab：虎扑评分（局胶囊 第3局/第2局/第1局 + 队伍切换 + 选手评分卡与热评）｜积分榜（表格 + 排名规则）
 */
@Component
export struct LolMatchScorePage {
  /** JSON 字符串（LolMatchNavPayload） */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @StorageLink('topAvoidPx') topAvoidPx: number = 0;

  @State pageTitle: string = '赛事详情';
  @State homeName: string = '';
  @State awayName: string = '';
  @State homeLogo: string = '';
  @State awayLogo: string = '';
  @State homeScore: string = '';
  @State awayScore: string = '';
  @State stageText: string = '';
  @State statusDesc: string = '';
  @State matchStatus: string = '';
  @State scoreCountText: string = '';

  @State tabSel: number = 0;
  @State gameSel: number = 0;
  @State teamSel: number = 0;

  @State games: LolGameInfo[] = [];
  @State players: LolPlayerScore[] = [];
  @State rootState: LoadState = LoadState.Loading;
  @State gameLoading: boolean = false;

  @State board: LolStandingBoard = new LolStandingBoard();
  @State standState: LoadState = LoadState.Loading;
  private standLoaded: boolean = false;

  private payload: LolMatchNavPayload = new LolMatchNavPayload();
  private root: LolScoreRoot | null = null;
  private gameCache: Map<string, LolPlayerScore[]> = new Map<string, LolPlayerScore[]>();
  private loadSeq: number = 0;

  aboutToAppear(): void {
    try {
      const p = JSON.parse(this.param) as LolMatchNavPayload;
      if (p) {
        this.payload = p;
      }
    } catch (e) {
    }
    const p: LolMatchNavPayload = this.payload;
    this.homeName = p.homeName;
    this.awayName = p.awayName;
    this.homeLogo = p.homeLogo;
    this.awayLogo = p.awayLogo;
    this.homeScore = p.homeScore;
    this.awayScore = p.awayScore;
    this.matchStatus = p.status;
    this.statusDesc = p.statusDesc;
    this.scoreCountText = p.scoreCountText;
    this.stageText = p.stageShort.length > 0 ? p.stageShort : p.intro;
    const prefix: string = LolApi.extractCompPrefix(p.intro);
    if (prefix.length > 0) {
      this.pageTitle = prefix;
    }
    if (p.outBizType.length > 0 && p.outBizNo.length > 0) {
      this.loadRoot();
    } else {
      this.rootState = LoadState.Empty;
      this.standState = LoadState.Loading;
      this.loadStandings();
    }
  }

  private async loadRoot(): Promise<void> {
    this.rootState = LoadState.Loading;
    try {
      const r: LolScoreRoot = await LolApi.getScoreRoot(this.payload.outBizType, this.payload.outBizNo);
      this.root = r;
      if (r.compShort.length > 0) {
        this.pageTitle = r.compShort;
      }
      if (r.stageText.length > 0) {
        this.stageText = r.stageText;
      }
      if (r.homeName.length > 0) {
        this.homeName = r.homeName;
      }
      if (r.awayName.length > 0) {
        this.awayName = r.awayName;
      }
      if (r.homeLogo.length > 0) {
        this.homeLogo = r.homeLogo;
      }
      if (r.awayLogo.length > 0) {
        this.awayLogo = r.awayLogo;
      }
      // 总比分优先用赛程传入的比分（root.infoJson.homeTeamScore 偶有滞后），仅当未传入时用 root 的
      if (this.homeScore.length === 0 && r.homeScore.length > 0) {
        this.homeScore = r.homeScore;
        this.awayScore = r.awayScore;
      }
      this.games = r.games;
      this.rootState = LoadState.Ready;
      if (this.games.length > 0) {
        this.gameSel = 0;
        this.loadGame(0);
      } else {
        this.players = [];
      }
      // 预加载积分榜，切过去秒开
      this.loadStandings();
    } catch (e) {
      this.rootState = LoadState.Error;
      this.loadStandings();
    }
  }

  private async loadGame(idx: number): Promise<void> {
    const r: LolScoreRoot | null = this.root;
    if (r === null || idx < 0 || idx >= this.games.length) {
      this.players = [];
      return;
    }
    this.gameSel = idx;
    const g: LolGameInfo = this.games[idx];
    const ck: string = g.nodeId;
    const cached: LolPlayerScore[] | undefined = this.gameCache.get(ck);
    if (cached !== undefined) {
      this.players = cached;
      this.gameLoading = false;
      return;
    }
    this.loadSeq = this.loadSeq + 1;
    const seq: number = this.loadSeq;
    this.gameLoading = true;
    this.players = [];
    try {
      const list: LolPlayerScore[] = await LolApi.getGamePlayers(r, g, this.payload.matchId);
      if (seq !== this.loadSeq) {
        return;
      }
      this.gameCache.set(ck, list);
      this.players = list;
      this.gameLoading = false;
    } catch (e) {
      if (seq === this.loadSeq) {
        this.players = [];
        this.gameLoading = false;
      }
    }
  }

  private async loadStandings(): Promise<void> {
    this.standState = LoadState.Loading;
    try {
      const intro: string = this.payload.intro.length > 0
        ? this.payload.intro
        : `${this.pageTitle}${this.stageText}`;
      const b: LolStandingBoard = await LolApi.getStandings(intro, this.stageText, this.payload.stageShort);
      this.board = b;
      this.standLoaded = true;
      this.standState = b.rows.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.standLoaded = false;
      this.standState = LoadState.Error;
    }
  }

  private switchMainTab(idx: number): void {
    if (this.tabSel === idx) {
      return;
    }
    this.tabSel = idx;
    if (idx === 1 && !this.standLoaded && this.standState !== LoadState.Loading) {
      this.loadStandings();
    }
  }

  private currentTeamPlayers(): LolPlayerScore[] {
    const wantSide: string = this.teamSel === 0 ? 'home' : 'away';
    const matched: LolPlayerScore[] = this.players.filter((p: LolPlayerScore) => p.side === wantSide);
    if (matched.length > 0) {
      return matched;
    }
    // 兜底：未识别出队伍归属时均分展示，保证列表不为空
    const anyAssigned: boolean = this.players.some((p: LolPlayerScore) => p.side.length > 0);
    if (anyAssigned) {
      return this.players.filter((p: LolPlayerScore) => p.side.length === 0);
    }
    return this.players.filter((_p: LolPlayerScore, idx: number) => idx % 2 === (this.teamSel === 0 ? 0 : 1));
  }

  private isLive(): boolean {
    return LolApi.isLiveStatus(this.matchStatus, this.statusDesc);
  }

  private isDone(): boolean {
    return LolApi.isDoneStatus(this.matchStatus, this.statusDesc);
  }

  private hasScore(): boolean {
    return (this.isDone() || this.isLive()) && (this.homeScore.length > 0 || this.awayScore.length > 0);
  }

  private statusLine(): string {
    if (this.statusDesc.length > 0) {
      return this.statusDesc;
    }
    if (this.isLive()) {
      return '进行中';
    }
    if (this.isDone()) {
      return '已结束';
    }
    return '未开始';
  }

  /* ---------------- 顶部导航与比分头 ---------------- */

  @Builder
  TopBar() {
    Column() {
      Row() {
        Row() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(24)
            .fontColor([$r('app.color.text_primary')])
        }
        .width(40)
        .height(40)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.pageStack.pop();
        })

        Text(this.pageTitle)
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
          .textAlign(TextAlign.Center)

        Row().width(40).height(40)
      }
      .width('100%')
      .height(44)
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .padding({ left: 8, right: 16, top: px2vp(this.topAvoidPx) + 4, bottom: 4 })
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  ScoreHeader() {
    Row() {
      Column({ space: 8 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.homeLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(56)
          .height(56)
        Text(this.homeName)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 6 }) {
        Text(this.stageText)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.hasScore()) {
          Text(`${this.homeScore} - ${this.awayScore}`)
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isLive() ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
        } else {
          Text('VS')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_secondary'))
        }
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
      .width(140)
      .alignItems(HorizontalAlign.Center)

      Column({ space: 8 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.awayLogo,
            objectFit: ImageFit.Contain
          }
        })
          .width(56)
          .height(56)
        Text(this.awayName)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 14, bottom: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  MainTabItem(label: string, idx: number) {
    Column({ space: 6 }) {
      Text(label)
        .fontSize(16)
        .fontWeight(this.tabSel === idx ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.tabSel === idx ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      Row()
        .width(32)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.tabSel === idx ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 10, bottom: 8 })
    .onClick(() => {
      this.switchMainTab(idx);
    })
  }

  @Builder
  MainTabs() {
    Row() {
      this.MainTabItem('虎扑评分', 0)
      this.MainTabItem('积分榜', 1)
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_card'))
    .border({ width: { bottom: 0.5 }, color: $r('app.color.divider') })
  }

  /* ---------------- 虎扑评分 ---------------- */

  @Builder
  GameCapsules() {
    Row({ space: 10 }) {
      ForEach(this.games, (g: LolGameInfo, idx: number) => {
        Text(g.name)
          .fontSize(13)
          .fontWeight(this.gameSel === idx ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.gameSel === idx ? Color.White : $r('app.color.text_secondary'))
          .padding({ left: 16, right: 16, top: 7, bottom: 7 })
          .backgroundColor(this.gameSel === idx ? $r('app.color.brand_primary') : $r('app.color.tag_bg'))
          .borderRadius(16)
          .onClick(() => {
            this.loadGame(idx);
          })
      }, (g: LolGameInfo) => `bo_${g.nodeId}_${g.boNum}`)
      Blank()
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 8 })
  }

  @Builder
  TeamSwitch() {
    Row() {
      Row({ space: 6 }) {
        if (this.homeLogo.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: this.homeLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(20)
            .height(20)
        }
        Text(this.homeName.length > 0 ? this.homeName : '主队')
          .fontSize(14)
          .fontWeight(this.teamSel === 0 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.teamSel === 0 ? Color.White : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .height(40)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(this.teamSel === 0 ? $r('app.color.brand_primary') : Color.Transparent)
      .borderRadius(Radius.sm)
      .onClick(() => {
        this.teamSel = 0;
      })

      Row({ space: 6 }) {
        if (this.awayLogo.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: this.awayLogo,
              objectFit: ImageFit.Contain
            }
          })
            .width(20)
            .height(20)
        }
        Text(this.awayName.length > 0 ? this.awayName : '客队')
          .fontSize(14)
          .fontWeight(this.teamSel === 1 ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(this.teamSel === 1 ? Color.White : $r('app.color.text_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .layoutWeight(1)
      .height(40)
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
  PlayerCard(p: LolPlayerScore) {
    Column() {
      Row({ space: 12 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: p.avatar,
            objectFit: ImageFit.Cover,
            border: { radius: 8 }
          }
        })
          .width(58)
          .height(58)
          .backgroundColor($r('app.color.tag_bg'))

        Column() {
          Text(p.name)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 3 }) {
          Row({ space: 1 }) {
            ForEach([0, 1, 2, 3, 4], (i: number) => {
              Text('★')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }, (i: number) => `s_${i}`)
          }
          .justifyContent(FlexAlign.End)

          Text(p.scoreAvg > 0 ? p.scoreAvg.toFixed(1) : '—')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.score_blue'))
            .maxLines(1)
          Text(p.scoreCount > 0 ? `${p.scoreCount} JRs评分` : '暂无评分')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
        .width(96)
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: 14, right: 14, top: 14, bottom: p.hotComment.length > 0 ? 12 : 14 })

      if (p.hotComment.length > 0) {
        Row({ space: 6 }) {
          Text('“')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FF9F2E')
            .lineHeight(20)
          Text(p.hotComment)
            .fontSize(12)
            .fontColor('#F5B251')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
            .lineHeight(18)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)
        .padding({ left: 14, right: 14, top: 9, bottom: 10 })
        .backgroundColor('#262A33')
      }
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(10)
    .clip(true)
    .onClick(() => {
      this.openPlayerScore(p);
    })
  }

  private openPlayerScore(p: LolPlayerScore): void {
    if (p.outBizNo.length === 0) {
      return;
    }
    const param: string = LolApi.playerNavParam(p, this.payload.matchId, this.homeName, this.awayName,
      this.homeScore, this.awayScore, this.homeLogo, this.awayLogo);
    this.pageStack.pushPathByName(RouteName.PLAYER_SCORE, param);
  }

  @Builder
  ScoreTab() {
    Column() {
      if (this.rootState === LoadState.Ready && this.games.length > 0) {
        this.GameCapsules()
        Column() {
          this.TeamSwitch()
        }
        .padding({ left: Spacing.lg, right: Spacing.lg, bottom: 8 })

        if (this.gameLoading) {
          Column() {
            LoadingProgress()
              .width(30)
              .height(30)
              .color($r('app.color.text_tertiary'))
            Text('正在加载本局选手评分…')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
              .margin({ top: 10 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.currentTeamPlayers().length > 0) {
          List({ space: 0 }) {
            ForEach(this.currentTeamPlayers(), (p: LolPlayerScore, idx: number) => {
              ListItem() {
                Column() {
                  this.PlayerCard(p)
                }
                .width('100%')
                .padding({ left: Spacing.lg, right: Spacing.lg, top: 5, bottom: 5 })
              }
            }, (p: LolPlayerScore, idx: number) => `p_${this.gameSel}_${this.teamSel}_${p.playerId}_${idx}`)
            ListItem() {
              Text('评分为虎扑 JRs 真实打分 · 每局独立统计')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 10, bottom: 24 })
            }
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .cachedCount(4)
        } else {
          Column() {
            Text(this.isDone() ? '本局暂无该队选手评分数据' : '比赛尚未结束或无该局选手评分')
              .fontSize(13)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        }
      } else if (this.rootState === LoadState.Loading) {
        Column() {
          LoadingProgress()
            .width(34)
            .height(34)
            .color($r('app.color.text_tertiary'))
          Text('正在加载虎扑评分…')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 10 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.rootState === LoadState.Error) {
        StateView({
          state: this.rootState,
          message: '评分数据加载失败',
          onRetry: () => {
            this.loadRoot();
          }
        })
          .width('100%')
          .layoutWeight(1)
      } else {
        Column() {
          Text('本场暂无虎扑评分数据')
            .fontSize(13)
            .fontColor($r('app.color.text_tertiary'))
          Text(this.scoreCountText)
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 6 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor($r('app.color.bg_page'))
  }

  /* ---------------- 积分榜 ---------------- */

  @Builder
  StandingHeaderRow() {
    Row() {
      Text('排名')
        .width(34)
        .fontSize(11)
        .fontColor($r('app.color.text_secondary'))
      Text('队伍')
        .layoutWeight(1)
        .fontSize(11)
        .fontColor($r('app.color.text_secondary'))
      Text('胜/负')
        .width(64)
        .fontSize(11)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.text_secondary'))
      Text('+/-')
        .width(56)
        .fontSize(11)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 10, bottom: 8 })
  }

  @Builder
  StandingRow(row: LolStandingRow) {
    Row() {
      Text(`${row.rank}`)
        .fontSize(14)
        .fontWeight(row.rank <= 3 ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(row.rank <= 3 ? $r('app.color.brand_primary') : $r('app.color.text_primary'))
        .width(34)
        .textAlign(TextAlign.Center)
      Row({ space: 8 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: row.logo,
            objectFit: ImageFit.Contain
          }
        })
          .width(26)
          .height(26)
        Text(row.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
      }
      .layoutWeight(1)
      .alignItems(VerticalAlign.Center)

      Text(row.recordText)
        .width(64)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
      Text(row.diffText)
        .width(56)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(row.gameDiff > 0 ? $r('app.color.score_blue') : (row.gameDiff < 0 ? $r('app.color.brand_primary') : $r('app.color.text_primary')))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 10, right: 14, top: 11, bottom: 11 })
  }

  @Builder
  RuleBlock() {
    Column({ space: 6 }) {
      Text('排名规则')
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
      Text('1. 同阶段单循环赛程中，各队按大场胜场数排名，胜场数高者名次靠前（胜/负列为大场胜场/负场）。\n' +
        '2. 若大场胜场数相同，依次比较净胜小局数（+/-，即总胜小局数减去总负小局数）、相互交手战绩。\n' +
        '3. 榜单仅统计已结束的比赛，进行中或未开始的场次不计入胜/负与净胜局。')
        .fontSize(11)
        .lineHeight(18)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
    }
    .width('100%')
    .padding(12)
    .margin({ top: 10, bottom: 28 })
    .backgroundColor($r('app.color.tag_bg'))
    .borderRadius(8)
  }

  @Builder
  StandingsTab() {
    if (this.standState === LoadState.Ready) {
      Scroll() {
        Column() {
          Row() {
            Text(this.board.title)
              .fontSize(14)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
            Blank()
            if (this.stageText.length > 0) {
              Text(this.stageText)
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
          }
          .width('100%')
          .padding({ left: Spacing.lg, right: Spacing.lg, top: 14, bottom: 10 })

          Column() {
            this.StandingHeaderRow()
            ForEach(this.board.rows, (row: LolStandingRow, idx: number) => {
              Column() {
                Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                this.StandingRow(row)
              }
            }, (row: LolStandingRow, idx: number) => `st_${row.rank}_${row.name}_${idx}`)
          }
          .width('100%')
          .backgroundColor($r('app.color.bg_card'))
          .margin({ bottom: 2 })

          Column() {
            this.RuleBlock()
          }
          .width('100%')
          .padding({ left: Spacing.lg, right: Spacing.lg })
        }
        .width('100%')
      }
      .width('100%')
      .layoutWeight(1)
      .backgroundColor($r('app.color.bg_page'))
      .scrollBar(BarState.Off)
    } else if (this.standState === LoadState.Loading) {
      Column() {
        LoadingProgress()
          .width(32)
          .height(32)
          .color($r('app.color.text_tertiary'))
        Text('正在统计积分榜…')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ top: 10 })
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_page'))
    } else {
      Column() {
        Text(this.standState === LoadState.Error ? '积分榜加载失败' : '该阶段暂未产生已结束比赛，暂无积分榜')
          .fontSize(13)
          .fontColor($r('app.color.text_tertiary'))
        if (this.standState === LoadState.Error) {
          Text('点击重试')
            .fontSize(13)
            .fontColor($r('app.color.brand_primary'))
            .margin({ top: 12 })
            .onClick(() => {
              this.loadStandings();
            })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_page'))
    }
  }

  build() {
    NavDestination() {
      Column() {
        this.TopBar()
        this.ScoreHeader()
        this.MainTabs()
        if (this.tabSel === 0) {
          this.ScoreTab()
        } else {
          this.StandingsTab()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.bg_page'))
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.bg_page'))
  }
}
