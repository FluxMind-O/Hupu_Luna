import { NbaApi } from '../network/NbaApi';
import { SoccerApi } from '../network/SoccerApi';
import { MatchDay, MatchItem, RankRow, RankSection, RankCategory } from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { AppNavBar } from '../views/AppNavBar';

/** NBA 二级页页签 */
const TAB_SCHEDULE: number = 0;
const TAB_TEAM: number = 1;
const TAB_PLAYER: number = 2;
const TAB_ROOKIE: number = 3;
const TAB_DAILY: number = 4;

/**
 * NBA 二级页（首页“查看近期全部热门比赛”进入）：
 * 顶部页签 = 赛程 / 球队榜 / 球员榜 / 新秀榜 / 日榜。
 * 足球 / CBA 仅保留赛程时间线。
 */
@Component
export struct MatchListPage {
  /** 格式："league||title"，league: nba / cba / soccer */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @State days: MatchDay[] = [];
  @State state: LoadState = LoadState.Loading;
  @State pageTitle: string = '近期比赛';
  private league: string = '';
  private listScroller: Scroller = new Scroller();

  /** 主页签（仅 NBA 显示页签栏） */
  @State mainTab: number = TAB_SCHEDULE;

  /** ---- 球队榜 ---- */
  @State teamSections: RankSection[] = [];
  @State teamCats: RankCategory[] = [];
  @State teamSel: number = 0;
  @State teamRows: RankRow[] = [];
  @State teamPageState: LoadState = LoadState.Loading;
  @State teamRowsState: LoadState = LoadState.Ready;
  private teamLoaded: boolean = false;

  /** ---- 球员榜（基础 / 进阶） ---- */
  @State playerMode: number = 0;
  @State playerBasic: RankCategory[] = [];
  @State playerAdv: RankCategory[] = [];
  @State playerSel: number = 0;
  @State playerRows: RankRow[] = [];
  @State playerState: LoadState = LoadState.Loading;
  private playerCatsLoaded: boolean = false;

  /** ---- 新秀榜 ---- */
  @State rookieCats: RankCategory[] = [];
  @State rookieSel: number = 0;
  @State rookieRows: RankRow[] = [];
  @State rookieState: LoadState = LoadState.Loading;
  private rookieInited: boolean = false;

  /** ---- 日榜 ---- */
  @State dailySections: RankSection[] = [];
  @State dailySel: number = 0;
  @State dailyState: LoadState = LoadState.Loading;
  private dailyLoaded: boolean = false;

  aboutToAppear(): void {
    const parts: string[] = this.param.split('||');
    if (parts.length >= 1) {
      this.league = parts[0];
    }
    if (parts.length >= 2 && parts[1].length > 0) {
      this.pageTitle = parts[1];
    }
    this.load();
  }

  private async load(): Promise<void> {
    this.state = LoadState.Loading;
    try {
      let raw: MatchDay[] = [];
      if (this.league === 'soccer') {
        raw = await SoccerApi.getAllDays();
      } else if (this.league === 'cba') {
        raw = await NbaApi.getCbaSchedule();
      } else {
        raw = await NbaApi.getSchedule();
      }
      this.days = this.sortAscending(raw);
      this.state = this.days.length > 0 ? LoadState.Ready : LoadState.Empty;
      // 渲染完成后定位到"今天"：上方为更早的历史比赛，下方为未来赛程
      setTimeout(() => {
        this.jumpToToday();
      }, 150);
    } catch (e) {
      this.state = LoadState.Error;
    }
  }

  private isNba(): boolean {
    return this.league === 'nba';
  }

  /** 切换主页签，首次进入时按需加载对应榜单数据 */
  private switchMainTab(tab: number): void {
    if (this.mainTab === tab) {
      return;
    }
    this.mainTab = tab;
    if (tab === TAB_TEAM) {
      this.ensureTeamLoaded();
    } else if (tab === TAB_PLAYER) {
      this.ensurePlayerLoaded();
    } else if (tab === TAB_ROOKIE) {
      this.ensureRookieLoaded();
    } else if (tab === TAB_DAILY) {
      this.ensureDailyLoaded();
    }
  }

  /** 按日期升序（时间线：上早下晚） */
  private sortAscending(raw: MatchDay[]): MatchDay[] {
    const result: MatchDay[] = raw.slice();
    result.sort((a: MatchDay, b: MatchDay): number => {
      if (a.day < b.day) {
        return -1;
      }
      if (a.day > b.day) {
        return 1;
      }
      return 0;
    });
    return result;
  }

  /** 定位到今天（今天无比赛则取最近的过去比赛日；全为未来则回到顶部） */
  private jumpToToday(): void {
    if (this.days.length === 0) {
      return;
    }
    const today: string = SoccerApi.todayStr();
    let target: number = -1;
    for (let i: number = 0; i < this.days.length; i++) {
      if (this.days[i].day <= today) {
        target = i;
      } else {
        break;
      }
    }
    if (target < 0) {
      target = 0;
    }
    try {
      this.listScroller.scrollToIndex(target, false);
    } catch (e) {
    }
  }

  private isDone(m: MatchItem): boolean {
    return m.status === 'COMPLETED' || m.statusCn.indexOf('结束') >= 0;
  }

  private isLive(m: MatchItem): boolean {
    return !this.isDone(m) && (m.status === 'INPROGRESS' || m.status === 'STARTED' ||
      m.statusCn.indexOf('进行') >= 0);
  }

  private hasScore(m: MatchItem): boolean {
    return this.isDone(m) || this.isLive(m) || (m.homeScore.length > 0 && m.awayScore.length > 0);
  }

  private statusLabel(m: MatchItem): string {
    if (this.isDone(m)) {
      return m.statusCn.length > 0 ? m.statusCn : '已结束';
    }
    if (this.isLive(m)) {
      if (m.statusDesc.length > 0) {
        return m.statusDesc;
      }
      return m.statusCn.length > 0 ? m.statusCn : '进行中';
    }
    if (m.statusDesc.length > 0) {
      return m.statusDesc;
    }
    return m.statusCn.length > 0 ? m.statusCn : '未开始';
  }

  private timeText(m: MatchItem): string {
    if (m.matchTime.length >= 16) {
      return m.matchTime.substring(11, 16);
    }
    return m.matchTime;
  }

  private openMatch(m: MatchItem): void {
    if (m.matchId.length === 0) {
      return;
    }
    const p: string = `${m.matchId}||${m.homeTeamId}||${m.awayTeamId}||${m.homeName}||${m.awayName}||${m.homeScore}||${m.awayScore}||${m.homeLogo}||${m.awayLogo}||${m.stage}||${this.pageTitle}||${m.status}||${m.statusDesc}`;
    if (this.league === 'soccer') {
      this.pageStack.pushPathByName(RouteName.MATCH_REPORT, p);
      return;
    }
    this.pageStack.pushPathByName(RouteName.MATCH_SCORE, p);
  }

  private openPlayer(id: string): void {
    if (id.length === 0) {
      return;
    }
    this.pageStack.pushPathByName(RouteName.PLAYER_PROFILE, `${id}||NBA`);
  }

  /* ---------------- 球队榜 ---------------- */

  private ensureTeamLoaded(): void {
    if (this.teamLoaded) {
      return;
    }
    this.teamLoaded = true;
    this.loadTeamPage();
  }

  private async loadTeamPage(): Promise<void> {
    this.teamPageState = LoadState.Loading;
    try {
      const pp = await NbaApi.getTeamRankPage();
      this.teamSections = NbaApi.buildStandingSections(pp);
      this.teamCats = NbaApi.buildTeamStatCategories(pp);
      this.teamSel = 0;
      this.teamRowsState = LoadState.Ready;
      this.teamRows = [];
      this.teamPageState = LoadState.Ready;
    } catch (e) {
      this.teamPageState = LoadState.Error;
      this.teamLoaded = false;
    }
  }

  private teamNavCount(): number {
    return this.teamSections.length + this.teamCats.length;
  }

  private teamNavName(idx: number): string {
    if (idx < this.teamSections.length) {
      return this.teamSections[idx].title;
    }
    const ci: number = idx - this.teamSections.length;
    return ci >= 0 && ci < this.teamCats.length ? this.teamCats[ci].name : '';
  }

  private teamSelIsStanding(): boolean {
    return this.teamSel < this.teamSections.length;
  }

  private selectTeamNav(idx: number): void {
    if (idx === this.teamSel) {
      return;
    }
    this.teamSel = idx;
    if (idx < this.teamSections.length) {
      this.teamRows = [];
      this.teamRowsState = LoadState.Ready;
      return;
    }
    const ci: number = idx - this.teamSections.length;
    if (ci >= 0 && ci < this.teamCats.length) {
      this.loadTeamStat(this.teamCats[ci].key);
    }
  }

  private async loadTeamStat(rankType: string): Promise<void> {
    this.teamRowsState = LoadState.Loading;
    this.teamRows = [];
    try {
      const rows: RankRow[] = await NbaApi.getTeamStatRank(rankType);
      // 请求期间用户可能已切走，只接受当前仍选中的统计分类
      if (!this.teamSelIsStanding()) {
        const ci: number = this.teamSel - this.teamSections.length;
        if (ci < 0 || ci >= this.teamCats.length || this.teamCats[ci].key !== rankType) {
          return;
        }
      }
      this.teamRows = rows;
      this.teamRowsState = LoadState.Ready;
    } catch (e) {
      this.teamRowsState = LoadState.Error;
    }
  }

  /* ---------------- 球员榜 ---------------- */

  private ensurePlayerLoaded(): void {
    if (!this.playerCatsLoaded) {
      this.playerCatsLoaded = true;
      this.loadPlayerCats();
      return;
    }
    if (this.playerRows.length === 0 && this.playerState !== LoadState.Loading) {
      this.loadPlayerRank();
    }
  }

  private async loadPlayerCats(): Promise<void> {
    this.playerAdv = NbaApi.playerAdvancedCategories();
    this.playerState = LoadState.Loading;
    try {
      this.playerBasic = await NbaApi.getPlayerRankBasicCategories();
    } catch (e) {
      this.playerBasic = [];
    }
    if (this.playerBasic.length === 0 && this.playerAdv.length > 0) {
      this.playerMode = 1;
    }
    this.playerSel = 0;
    await this.loadPlayerRank();
  }

  private currentPlayerCats(): RankCategory[] {
    return this.playerMode === 0 ? this.playerBasic : this.playerAdv;
  }

  private switchPlayerMode(mode: number): void {
    if (this.playerMode === mode) {
      return;
    }
    this.playerMode = mode;
    this.playerSel = 0;
    this.playerRows = [];
    this.loadPlayerRank();
  }

  private selectPlayerCat(idx: number): void {
    if (this.playerSel === idx) {
      return;
    }
    this.playerSel = idx;
    this.loadPlayerRank();
  }

  private async loadPlayerRank(): Promise<void> {
    const cats: RankCategory[] = this.currentPlayerCats();
    if (this.playerSel < 0 || this.playerSel >= cats.length) {
      this.playerRows = [];
      this.playerState = LoadState.Empty;
      return;
    }
    const cat: RankCategory = cats[this.playerSel];
    this.playerState = LoadState.Loading;
    this.playerRows = [];
    try {
      const rows: RankRow[] = await NbaApi.getPlayerRank(cat.key, 'normal');
      const nowCats: RankCategory[] = this.currentPlayerCats();
      if (this.playerSel >= nowCats.length || nowCats[this.playerSel].key !== cat.key) {
        return;
      }
      this.playerRows = rows;
      this.playerState = rows.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.playerState = LoadState.Error;
    }
  }

  /* ---------------- 新秀榜 ---------------- */

  private ensureRookieLoaded(): void {
    if (this.rookieInited) {
      return;
    }
    this.rookieInited = true;
    this.rookieCats = NbaApi.playerRookieCategories();
    this.rookieSel = 0;
    this.loadRookieRank();
  }

  private selectRookieCat(idx: number): void {
    if (this.rookieSel === idx) {
      return;
    }
    this.rookieSel = idx;
    this.loadRookieRank();
  }

  private async loadRookieRank(): Promise<void> {
    if (this.rookieSel < 0 || this.rookieSel >= this.rookieCats.length) {
      return;
    }
    const cat: RankCategory = this.rookieCats[this.rookieSel];
    this.rookieState = LoadState.Loading;
    this.rookieRows = [];
    try {
      const rows: RankRow[] = await NbaApi.getPlayerRank(cat.key, 'rookie');
      if (this.rookieSel < 0 || this.rookieSel >= this.rookieCats.length ||
        this.rookieCats[this.rookieSel].key !== cat.key) {
        return;
      }
      this.rookieRows = rows;
      this.rookieState = rows.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.rookieState = LoadState.Error;
    }
  }

  /* ---------------- 日榜 ---------------- */

  private ensureDailyLoaded(): void {
    if (this.dailyLoaded) {
      return;
    }
    this.dailyLoaded = true;
    this.loadDaily();
  }

  private async loadDaily(): Promise<void> {
    this.dailyState = LoadState.Loading;
    try {
      const sections: RankSection[] = await NbaApi.getDailyRankSections();
      this.dailySections = sections;
      this.dailySel = 0;
      this.dailyState = sections.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.dailyState = LoadState.Error;
      this.dailyLoaded = false;
    }
  }

  private selectDailyCat(idx: number): void {
    this.dailySel = idx;
  }

  /* ---------------- 通用行样式 ---------------- */

  /** 排名数字：前三红色 */
  @Builder
  RankNo(n: number) {
    Text(`${n}`)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .fontColor(n <= 3 ? $r('app.color.brand_primary') : $r('app.color.text_tertiary'))
      .width(22)
      .textAlign(TextAlign.Center)
  }

  /** 球员榜左侧分类栏（直接读组件状态，保证基础/进阶切换后刷新） */
  @Builder
  PlayerSideBar() {
    Scroll() {
      Column() {
        ForEach(this.playerMode === 0 ? this.playerBasic : this.playerAdv, (c: RankCategory, idx: number) => {
          Row() {
            if (this.playerSel === idx) {
              Row()
                .width(3)
                .height(18)
                .borderRadius(2)
                .backgroundColor($r('app.color.brand_primary'))
            }
            Text(c.name)
              .fontSize(13)
              .fontWeight(this.playerSel === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.playerSel === idx
                ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(46)
          .alignItems(VerticalAlign.Center)
          .margin({ top: idx === 0 ? 10 : 0 })
          .backgroundColor(this.playerSel === idx ? $r('app.color.bg_card') : Color.Transparent)
          .onClick(() => {
            this.selectPlayerCat(idx);
          })
        }, (c: RankCategory, idx: number) => `pside_${this.playerMode}_${idx}_${c.key}`)
      }
      .width('100%')
    }
    .width(92)
    .height('100%')
    .backgroundColor($r('app.color.tag_bg'))
    .scrollBar(BarState.Off)
  }

  /** 球队榜左侧分类栏（含本地战绩分组 + 远端统计分类） */
  @Builder
  TeamSideBar() {
    Scroll() {
      Column() {
        ForEach(this.teamSections, (s: RankSection, idx: number) => {
          Row() {
            if (this.teamSel === idx) {
              Row()
                .width(3)
                .height(18)
                .borderRadius(2)
                .backgroundColor($r('app.color.brand_primary'))
            }
            Text(s.title)
              .fontSize(13)
              .fontWeight(this.teamSel === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.teamSel === idx ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(46)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.teamSel === idx ? $r('app.color.bg_card') : Color.Transparent)
          .onClick(() => {
            this.selectTeamNav(idx);
          })
        }, (s: RankSection, idx: number) => `tside_${idx}_${s.title}`)

        ForEach(this.teamCats, (c: RankCategory, idx: number) => {
          Row() {
            if (this.teamSel === this.teamSections.length + idx) {
              Row()
                .width(3)
                .height(18)
                .borderRadius(2)
                .backgroundColor($r('app.color.brand_primary'))
            }
            Text(c.name)
              .fontSize(13)
              .fontWeight(this.teamSel === this.teamSections.length + idx
                ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.teamSel === this.teamSections.length + idx
                ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(46)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.teamSel === this.teamSections.length + idx
            ? $r('app.color.bg_card') : Color.Transparent)
          .onClick(() => {
            this.selectTeamNav(this.teamSections.length + idx);
          })
        }, (c: RankCategory, idx: number) => `tcat_${idx}_${c.key}`)
      }
      .width('100%')
    }
    .width(92)
    .height('100%')
    .backgroundColor($r('app.color.tag_bg'))
    .scrollBar(BarState.Off)
  }

  /** 战绩表头 */
  @Builder
  StandingHeader(rows: RankRow[]) {
    Row() {
      Text('排名')
        .width(34)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
      Text('球队')
        .layoutWeight(1)
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
      Text(rows.length > 0 && rows[0].col3.indexOf('-') >= 0 && rows[0].col2.indexOf('%') < 0 ? '分区' : '胜-负')
        .width(52)
        .fontSize(11)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.text_tertiary'))
      Text(rows.length > 0 && rows[0].col2.indexOf('%') >= 0 ? '胜率/胜差' : '联盟')
        .width(76)
        .fontSize(11)
        .textAlign(TextAlign.Center)
        .fontColor($r('app.color.text_tertiary'))
      Text(rows.length > 0 && rows[0].col3.indexOf('-') >= 0 && rows[0].col2.indexOf('%') < 0 ? '分区' : '近况')
        .width(52)
        .fontSize(11)
        .textAlign(TextAlign.End)
        .fontColor($r('app.color.text_tertiary'))
    }
    .width('100%')
    .height(34)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 球队战绩行 */
  @Builder
  StandingRow(row: RankRow) {
    Row() {
      this.RankNo(row.rank)
      ImageKnifeComponent({
        imageKnifeOption: {
          loadSrc: row.logo,
          objectFit: ImageFit.Contain
        }
      })
        .width(24)
        .height(24)
      Text(row.name)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 6 })
      Text(row.col1)
        .width(52)
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .textAlign(TextAlign.Center)
      Text(row.col2)
        .width(76)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.Center)
      Text(row.col3)
        .width(52)
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 12 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 球队统计行 */
  @Builder
  TeamStatRow(row: RankRow) {
    Row() {
      this.RankNo(row.rank)
      ImageKnifeComponent({
        imageKnifeOption: {
          loadSrc: row.logo,
          objectFit: ImageFit.Contain
        }
      })
        .width(24)
        .height(24)
      Text(row.name)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
        .margin({ left: 6 })
      Text(row.value)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
    }
    .width('100%')
    .height(48)
    .padding({ left: 12, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 球员/新秀/日榜通用行 */
  @Builder
  PlayerRankRow(row: RankRow) {
    Row() {
      this.RankNo(row.rank)
      ImageKnifeComponent({
        imageKnifeOption: {
          loadSrc: row.logo,
          objectFit: ImageFit.Cover,
          border: { radius: 17 }
        }
      })
        .width(34)
        .height(34)
      Column({ space: 2 }) {
        Text(row.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        if (row.extra.length > 0) {
          Text(row.extra)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        } else if (row.sub.indexOf('·') >= 0) {
          Text(row.sub)
            .fontSize(11)
            .fontColor($r('app.color.text_secondary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .margin({ left: 8 })
      .alignItems(HorizontalAlign.Start)

      Column({ space: 2 }) {
        Text(row.sub.indexOf('·') >= 0 ? row.value : row.sub)
          .fontSize(row.sub.indexOf('·') >= 0 ? 15 : 12)
          .fontWeight(row.sub.indexOf('·') >= 0 ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(row.sub.indexOf('·') >= 0
            ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
          .maxLines(1)
        if (row.sub.indexOf('·') < 0) {
          Text(row.value)
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
        }
      }
      .alignItems(HorizontalAlign.End)
      .margin({ left: 6 })
    }
    .width('100%')
    .height(56)
    .padding({ left: 12, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      if (row.isPlayer) {
        this.openPlayer(row.id);
      }
    })
  }

  @Builder
  TabItem(label: string, tab: number) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.mainTab === tab ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.mainTab === tab ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        .maxLines(1)
      Row()
        .width(28)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.mainTab === tab ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .padding({ left: 2, right: 2 })
    .onClick(() => {
      this.switchMainTab(tab);
    })
  }

  @Builder
  MainTabs() {
    Scroll() {
      Row({ space: 20 }) {
        this.TabItem('赛程', TAB_SCHEDULE)
        this.TabItem('球队榜', TAB_TEAM)
        this.TabItem('球员榜', TAB_PLAYER)
        this.TabItem('新秀榜', TAB_ROOKIE)
        this.TabItem('日榜', TAB_DAILY)
      }
      .padding({ left: Spacing.lg, right: Spacing.lg })
      .alignItems(VerticalAlign.Center)
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(44)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 赛程页签内容（原时间线列表） */
  @Builder
  ScheduleTab() {
    Column() {
      Text('↑ 更早的比赛在上方 · ↓ 未来赛程在下方')
        .fontSize(11)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding({ top: 8, bottom: 4 })
        .backgroundColor($r('app.color.bg_page'))

      List({ space: 0, scroller: this.listScroller }) {
        ForEach(this.days, (day: MatchDay) => {
          ListItemGroup({ header: this.DayHeader(day.dayLabel, day.day) }) {
            ForEach(day.matches, (m: MatchItem) => {
              ListItem() {
                Column() {
                  this.MatchRow(m)
                  Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                }
              }
            }, (m: MatchItem, idx: number) => `${day.day}_${m.matchId}_${idx}`)
          }
        }, (day: MatchDay) => `day_${day.day}`)

        ListItem() {
          Text(this.league === 'soccer'
            ? '数据来自虎扑足球赛程 · 点击比赛查看战报'
            : '数据来自虎扑篮球赛程 · 点击比赛查看实时评分与球员数据')
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 16, bottom: 24 })
        }
      }
      .sticky(StickyStyle.Header)
      .cachedCount(4)
      .width('100%')
      .layoutWeight(1)
      .backgroundColor($r('app.color.bg_page'))
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 球队榜页签内容 */
  @Builder
  TeamTab() {
    if (this.teamPageState === LoadState.Loading) {
      Column() {
        LoadingProgress()
          .width(32)
          .height(32)
          .color($r('app.color.text_tertiary'))
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else if (this.teamPageState === LoadState.Error) {
      StateView({
        state: this.teamPageState,
        message: '球队榜加载失败',
        onRetry: () => {
          this.teamLoaded = false;
          this.ensureTeamLoaded();
        }
      })
        .width('100%')
        .layoutWeight(1)
    } else {
      Row() {
        this.TeamSideBar()
        Column() {
          if (this.teamSelIsStanding()) {
            List({ space: 0 }) {
              ForEach(this.teamSections[this.teamSel].rows, (row: RankRow, idx: number) => {
                ListItem() {
                  Column() {
                    if (idx === 0) {
                      this.StandingHeader(this.teamSections[this.teamSel].rows)
                    }
                    this.StandingRow(row)
                    Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                  }
                }
              }, (row: RankRow, idx: number) => `stand_${this.teamSel}_${idx}_${row.id}`)
            }
            .width('100%')
            .layoutWeight(1)
            .backgroundColor($r('app.color.bg_page'))
            .scrollBar(BarState.Off)
          } else if (this.teamRowsState === LoadState.Loading) {
            Column() {
              LoadingProgress()
                .width(28)
                .height(28)
                .color($r('app.color.text_tertiary'))
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          } else if (this.teamRowsState === LoadState.Error) {
            StateView({
              state: this.teamRowsState,
              message: '暂无数据',
              onRetry: () => {
                const ci: number = this.teamSel - this.teamSections.length;
                if (ci >= 0 && ci < this.teamCats.length) {
                  this.loadTeamStat(this.teamCats[ci].key);
                }
              }
            })
              .width('100%')
              .layoutWeight(1)
          } else {
            List({ space: 0 }) {
              ForEach(this.teamRows, (row: RankRow, idx: number) => {
                ListItem() {
                  Column() {
                    this.TeamStatRow(row)
                    Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                  }
                }
              }, (row: RankRow, idx: number) => `tstat_${this.teamSel}_${idx}_${row.id}`)
            }
            .width('100%')
            .layoutWeight(1)
            .backgroundColor($r('app.color.bg_page'))
            .scrollBar(BarState.Off)
          }
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .layoutWeight(1)
    }
  }

  /** 球员榜页签内容（基础/进阶） */
  @Builder
  PlayerTab() {
    Column() {
      Row({ space: 10 }) {
        Row() {
          Text('基础')
            .fontSize(13)
            .fontColor(this.playerMode === 0 ? Color.White : $r('app.color.text_secondary'))
        }
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .backgroundColor(this.playerMode === 0 ? $r('app.color.brand_primary') : $r('app.color.tag_bg'))
        .borderRadius(14)
        .onClick(() => {
          this.switchPlayerMode(0);
        })

        Row() {
          Text('进阶')
            .fontSize(13)
            .fontColor(this.playerMode === 1 ? Color.White : $r('app.color.text_secondary'))
        }
        .padding({ left: 14, right: 14, top: 6, bottom: 6 })
        .backgroundColor(this.playerMode === 1 ? $r('app.color.brand_primary') : $r('app.color.tag_bg'))
        .borderRadius(14)
        .onClick(() => {
          this.switchPlayerMode(1);
        })
        Blank()
        Text(NbaApi.currentNbaSeason() + '常规赛')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_card'))

      Row() {
        this.PlayerSideBar()
        if (this.playerState === LoadState.Loading) {
          Column() {
            LoadingProgress()
              .width(28)
              .height(28)
              .color($r('app.color.text_tertiary'))
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.playerState === LoadState.Ready) {
          List({ space: 0 }) {
            ForEach(this.playerRows, (row: RankRow, idx: number) => {
              ListItem() {
                Column() {
                  this.PlayerRankRow(row)
                  Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                }
              }
            }, (row: RankRow, idx: number) => `pr_${this.playerMode}_${this.playerSel}_${idx}_${row.id}`)
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg_page'))
          .scrollBar(BarState.Off)
        } else {
          StateView({
            state: this.playerState,
            message: '暂无榜单数据',
            onRetry: () => {
              this.loadPlayerRank();
            }
          })
            .width('100%')
            .layoutWeight(1)
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .layoutWeight(1)
  }

  /** 新秀榜左侧分类栏（独立实现，绑定 selectRookieCat） */
  @Builder
  RookieSideBar() {
    Scroll() {
      Column() {
        ForEach(this.rookieCats, (c: RankCategory, idx: number) => {
          Row() {
            if (this.rookieSel === idx) {
              Row()
                .width(3)
                .height(18)
                .borderRadius(2)
                .backgroundColor($r('app.color.brand_primary'))
            }
            Text(c.name)
              .fontSize(13)
              .fontWeight(this.rookieSel === idx ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.rookieSel === idx
                ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .height(46)
          .alignItems(VerticalAlign.Center)
          .backgroundColor(this.rookieSel === idx ? $r('app.color.bg_card') : Color.Transparent)
          .onClick(() => {
            this.selectRookieCat(idx);
          })
        }, (c: RankCategory, idx: number) => `rside_${idx}_${c.key}`)
      }
      .width('100%')
    }
    .width(92)
    .height('100%')
    .backgroundColor($r('app.color.tag_bg'))
    .scrollBar(BarState.Off)
  }

  /** 日榜页签内容 */
  @Builder
  DailyTab() {
    if (this.dailyState === LoadState.Loading) {
      Column() {
        LoadingProgress()
          .width(32)
          .height(32)
          .color($r('app.color.text_tertiary'))
        Text('正在汇总今日比赛球员数据…')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .margin({ top: 10 })
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else if (this.dailyState === LoadState.Ready) {
      Row() {
        Scroll() {
          Column() {
            ForEach(this.dailySections, (s: RankSection, idx: number) => {
              Row() {
                if (this.dailySel === idx) {
                  Row()
                    .width(3)
                    .height(18)
                    .borderRadius(2)
                    .backgroundColor($r('app.color.brand_primary'))
                }
                Text(s.title.replace('排行榜', ''))
                  .fontSize(13)
                  .fontWeight(this.dailySel === idx ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.dailySel === idx
                    ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
                  .maxLines(1)
                  .layoutWeight(1)
                  .textAlign(TextAlign.Center)
              }
              .width('100%')
              .height(46)
              .alignItems(VerticalAlign.Center)
              .backgroundColor(this.dailySel === idx ? $r('app.color.bg_card') : Color.Transparent)
              .onClick(() => {
                this.selectDailyCat(idx);
              })
            }, (s: RankSection, idx: number) => `dside_${idx}_${s.key}`)
          }
          .width('100%')
        }
        .width(92)
        .height('100%')
        .backgroundColor($r('app.color.tag_bg'))
        .scrollBar(BarState.Off)

        Column() {
          Row() {
            Text(this.dailySections[this.dailySel].title)
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            Text('数据')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .padding({ left: 12, right: 14, top: 10, bottom: 6 })
          .backgroundColor($r('app.color.bg_page'))

          List({ space: 0 }) {
            ForEach(this.dailySections[this.dailySel].rows, (row: RankRow, idx: number) => {
              ListItem() {
                Column() {
                  this.PlayerRankRow(row)
                  Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                }
              }
            }, (row: RankRow, idx: number) => `dr_${this.dailySel}_${idx}_${row.id}`)
          }
          .width('100%')
          .layoutWeight(1)
          .backgroundColor($r('app.color.bg_page'))
          .scrollBar(BarState.Off)
        }
        .layoutWeight(1)
        .height('100%')
      }
      .width('100%')
      .layoutWeight(1)
    } else {
      StateView({
        state: this.dailyState,
        message: '今日暂无比赛数据',
        onRetry: () => {
          this.dailyLoaded = false;
          this.ensureDailyLoaded();
        }
      })
        .width('100%')
        .layoutWeight(1)
    }
  }

  @Builder
  DayHeader(label: string, day: string) {
    Row() {
      Text(label.length > 0 ? label : day)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 6 })
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  TeamLine(logo: string, name: string, score: string, showScore: boolean) {
    Row({ space: 8 }) {
      ImageKnifeComponent({
        imageKnifeOption: {
          loadSrc: logo,
          objectFit: ImageFit.Contain
        }
      })
        .width(22)
        .height(22)
      Text(name)
        .fontSize(14)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (showScore) {
        Text(score)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
      }
    }
    .width('100%')
  }

  @Builder
  MatchRow(m: MatchItem) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text(this.timeText(m))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
        Text(m.stage)
          .fontSize(10)
          .fontColor($r('app.color.text_tertiary'))
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width(78)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        this.TeamLine(m.homeLogo, m.homeName, m.homeScore, this.hasScore(m))
        this.TeamLine(m.awayLogo, m.awayName, m.awayScore, this.hasScore(m))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text(this.statusLabel(m))
          .fontSize(12)
          .fontColor(this.isLive(m) ? $r('app.color.brand_primary')
            : (this.isDone(m) ? $r('app.color.text_secondary') : $r('app.color.score_blue')))
          .maxLines(1)
        if (this.isDone(m) && m.scorePv.length > 0) {
          Text(m.scorePv)
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
        if (this.isLive(m) && this.league !== 'soccer') {
          Text('实时评分 ›')
            .fontSize(10)
            .fontColor($r('app.color.brand_primary'))
        } else if (this.isDone(m) && this.league !== 'soccer') {
          Text('球员评分 ›')
            .fontSize(10)
            .fontColor($r('app.color.score_blue'))
        } else if (!this.isDone(m) && this.league !== 'soccer') {
          Text('比赛详情 ›')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width(88)
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      this.openMatch(m);
    })
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: this.pageTitle })
        if (this.isNba()) {
          this.MainTabs()
        }

        if (this.isNba() && this.mainTab === TAB_TEAM) {
          this.TeamTab()
        } else if (this.isNba() && this.mainTab === TAB_PLAYER) {
          this.PlayerTab()
        } else if (this.isNba() && this.mainTab === TAB_ROOKIE) {
          Column() {
            Row() {
              Text(NbaApi.currentNbaSeason() + '常规赛 · 新秀')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
            .width('100%')
            .padding({ left: 12, right: 12, top: 8, bottom: 8 })
            .backgroundColor($r('app.color.bg_card'))

            Row() {
              this.RookieSideBar()
              if (this.rookieState === LoadState.Loading) {
                Column() {
                  LoadingProgress()
                    .width(28)
                    .height(28)
                    .color($r('app.color.text_tertiary'))
                }
                .layoutWeight(1)
                .height('100%')
                .justifyContent(FlexAlign.Center)
              } else if (this.rookieState === LoadState.Ready) {
                List({ space: 0 }) {
                  ForEach(this.rookieRows, (row: RankRow, idx: number) => {
                    ListItem() {
                      Column() {
                        this.PlayerRankRow(row)
                        Divider().color($r('app.color.divider')).margin({ left: 12, right: 12 })
                      }
                    }
                  }, (row: RankRow, idx: number) => `rkt_${this.rookieSel}_${idx}_${row.id}`)
                }
                .layoutWeight(1)
                .height('100%')
                .backgroundColor($r('app.color.bg_page'))
                .scrollBar(BarState.Off)
              } else {
                StateView({
                  state: this.rookieState,
                  message: '暂无新秀数据',
                  onRetry: () => {
                    this.loadRookieRank();
                  }
                })
                  .layoutWeight(1)
                  .height('100%')
              }
            }
            .width('100%')
            .layoutWeight(1)
          }
          .width('100%')
          .layoutWeight(1)
        } else if (this.isNba() && this.mainTab === TAB_DAILY) {
          this.DailyTab()
        } else if (this.state === LoadState.Ready) {
          this.ScheduleTab()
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
            message: '暂无比赛数据',
            onRetry: () => {
              this.load();
            }
          })
            .width('100%')
            .layoutWeight(1)
            .backgroundColor($r('app.color.bg_page'))
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.bg_page'))
  }
}
