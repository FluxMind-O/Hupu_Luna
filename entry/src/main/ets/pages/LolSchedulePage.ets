import { LolApi, LolScheduleDay, LolScheduleMatch, LolScheduleData } from '../network/LolApi';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, RouteName } from '../common/Theme';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { AppNavBar } from '../views/AppNavBar';

/**
 * 英雄联盟赛事列表页（首页「查看近期全部热门比赛」进入，对齐官方图4）：
 * 顶部 Tab：赛程 / LPL赛程 / LCK赛程；按日期分组展示双方队标队名、比分、状态与评分人数。
 */
@Component
export struct LolSchedulePage {
  /** 可选参数："title"（标题，默认英雄联盟赛事） */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;

  @State tabSel: number = 0;
  @State refreshing: boolean = false;
  @State pageTitle: string = '英雄联盟赛事';

  @State allDays: LolScheduleDay[] = [];
  @State lplDays: LolScheduleDay[] = [];
  @State lckDays: LolScheduleDay[] = [];

  @State allState: LoadState = LoadState.Loading;
  @State lplState: LoadState = LoadState.Loading;
  @State lckState: LoadState = LoadState.Loading;

  private allLoaded: boolean = false;
  private lplLoaded: boolean = false;
  private lckLoaded: boolean = false;
  private anchorAll: string = '';
  private anchorLpl: string = '';
  private anchorLck: string = '';

  private listScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    if (this.param.length > 0) {
      this.pageTitle = this.param;
    }
    this.loadTab(0, false);
  }

  private async loadTab(tab: number, force: boolean): Promise<void> {
    const bid: string = tab === 0 ? 'lol' : (tab === 1 ? 'lpl' : 'lck');
    if (tab === 0) {
      if (this.allLoaded && !force) {
        return;
      }
      this.allState = LoadState.Loading;
    } else if (tab === 1) {
      if (this.lplLoaded && !force) {
        return;
      }
      this.lplState = LoadState.Loading;
    } else {
      if (this.lckLoaded && !force) {
        return;
      }
      this.lckState = LoadState.Loading;
    }
    try {
      const d: LolScheduleData = await LolApi.getSchedule(bid, force);
      const days: LolScheduleDay[] = d.days.slice().sort((a: LolScheduleDay, b: LolScheduleDay): number => {
        if (a.dayTime < b.dayTime) {
          return -1;
        }
        if (a.dayTime > b.dayTime) {
          return 1;
        }
        return 0;
      });
      if (tab === 0) {
        this.allDays = days;
        this.anchorAll = d.anchorMatchId;
        this.allLoaded = true;
        this.allState = days.length > 0 ? LoadState.Ready : LoadState.Empty;
      } else if (tab === 1) {
        this.lplDays = days;
        this.anchorLpl = d.anchorMatchId;
        this.lplLoaded = true;
        this.lplState = days.length > 0 ? LoadState.Ready : LoadState.Empty;
      } else {
        this.lckDays = days;
        this.anchorLck = d.anchorMatchId;
        this.lckLoaded = true;
        this.lckState = days.length > 0 ? LoadState.Ready : LoadState.Empty;
      }
      if (this.tabSel === tab) {
        setTimeout(() => {
          this.jumpToAnchor();
        }, 150);
      }
    } catch (e) {
      if (tab === 0) {
        this.allLoaded = false;
        this.allState = LoadState.Error;
      } else if (tab === 1) {
        this.lplLoaded = false;
        this.lplState = LoadState.Error;
      } else {
        this.lckLoaded = false;
        this.lckState = LoadState.Error;
      }
    }
  }

  private currentDays(): LolScheduleDay[] {
    return this.tabSel === 0 ? this.allDays : (this.tabSel === 1 ? this.lplDays : this.lckDays);
  }

  private currentState(): LoadState {
    return this.tabSel === 0 ? this.allState : (this.tabSel === 1 ? this.lplState : this.lckState);
  }

  /** 计算目标日期头在扁平 List 中的下标（日期头占 1 项 + 当天 N 场比赛） */
  private jumpToAnchor(): void {
    const days: LolScheduleDay[] = this.currentDays();
    if (days.length === 0) {
      return;
    }
    const anchorId: string = this.tabSel === 0 ? this.anchorAll : (this.tabSel === 1 ? this.anchorLpl : this.anchorLck);
    let target: number = -1;
    if (anchorId.length > 0) {
      for (let i: number = 0; i < days.length; i++) {
        for (const m of days[i].matches) {
          if (m.matchId === anchorId) {
            target = i;
            break;
          }
        }
        if (target >= 0) {
          break;
        }
      }
    }
    if (target < 0) {
      const now: Date = new Date();
      const today: string =
        `${now.getFullYear()}-${now.getMonth() + 1 < 10 ? '0' + (now.getMonth() + 1) : now.getMonth() + 1}-${now.getDate() < 10 ? '0' + now.getDate() : now.getDate()}`;
      for (let i: number = 0; i < days.length; i++) {
        if (days[i].dayTime <= today) {
          target = i;
        } else {
          break;
        }
      }
    }
    if (target < 0) {
      target = 0;
    }
    let flatIdx: number = 0;
    for (let k: number = 0; k < target && k < days.length; k++) {
      flatIdx += 1 + days[k].matches.length;
    }
    try {
      this.listScroller.scrollToIndex(flatIdx, false);
    } catch (e) {
    }
  }

  private switchTab(idx: number): void {
    if (this.tabSel === idx) {
      return;
    }
    this.tabSel = idx;
    this.loadTab(idx, false).then(() => {
      if (this.tabSel === idx && this.currentState() === LoadState.Ready) {
        setTimeout(() => {
          this.jumpToAnchor();
        }, 120);
      }
    });
  }

  private dayLabel(d: LolScheduleDay): string {
    if (d.dateBlock.length > 0) {
      return d.dateBlock;
    }
    const parts: string[] = d.dayTime.split('-');
    if (parts.length < 3) {
      return d.dayTime;
    }
    const weeks: string[] = ['日', '一', '二', '三', '四', '五', '六'];
    const dt: Date = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
    const w: string = weeks[dt.getDay()];
    return `${parseInt(parts[0], 10)}年${parseInt(parts[1], 10)}月${parseInt(parts[2], 10)}日 周${w}`;
  }

  private isDone(m: LolScheduleMatch): boolean {
    return LolApi.isDoneStatus(m.matchStatus, m.matchStatusDesc);
  }

  private isLive(m: LolScheduleMatch): boolean {
    return LolApi.isLiveStatus(m.matchStatus, m.matchStatusDesc);
  }

  private hasScore(m: LolScheduleMatch): boolean {
    return this.isDone(m) || this.isLive(m) || (m.homeScore.length > 0 && m.awayScore.length > 0);
  }

  private statusLabel(m: LolScheduleMatch): string {
    if (m.matchStatusDesc.length > 0) {
      return m.matchStatusDesc;
    }
    if (this.isDone(m)) {
      return '已结束';
    }
    if (this.isLive(m)) {
      return '进行中';
    }
    return '未开始';
  }

  @Builder
  DayHeader(label: string) {
    Row() {
      Text(label)
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_secondary'))
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 6 })
    .backgroundColor($r('app.color.bg_page'))
  }

  @Builder
  TeamLine(logo: string, name: string, score: string, showScore: boolean, isWinner: boolean) {
    Row({ space: 8 }) {
      ImageKnifeComponent({
        imageKnifeOption: {
          loadSrc: logo,
          objectFit: ImageFit.Contain
        }
      })
        .width(24)
        .height(24)
      Text(name)
        .fontSize(14)
        .fontWeight(isWinner && showScore ? FontWeight.Medium : FontWeight.Normal)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      if (showScore) {
        Text(score.length > 0 ? score : '-')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))
          .width(26)
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
  }

  @Builder
  MatchRow(m: LolScheduleMatch) {
    Row({ space: 10 }) {
      Column({ space: 4 }) {
        Text(m.timeText.length > 0 ? m.timeText : '--:--')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
          .maxLines(1)
        if (m.matchIntroduction.length > 0) {
          Text(m.matchIntroduction)
            .fontSize(10)
            .lineHeight(14)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .width(86)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 8 }) {
        this.TeamLine(m.homeLogo, m.homeName, m.homeScore, this.hasScore(m),
          this.isDone(m) && m.homeScore.length > 0 && m.awayScore.length > 0 &&
            parseInt(m.homeScore, 10) > parseInt(m.awayScore, 10))
        this.TeamLine(m.awayLogo, m.awayName, m.awayScore, this.hasScore(m),
          this.isDone(m) && m.homeScore.length > 0 && m.awayScore.length > 0 &&
            parseInt(m.awayScore, 10) > parseInt(m.homeScore, 10))
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Column({ space: 4 }) {
        Text(this.statusLabel(m))
          .fontSize(12)
          .fontColor(this.isLive(m) ? $r('app.color.brand_primary')
            : (this.isDone(m) ? $r('app.color.text_secondary') : $r('app.color.score_blue')))
          .maxLines(1)
        if (m.scoreCountText.length > 0) {
          Text(m.scoreCountText)
            .fontSize(10)
            .fontColor($r('app.color.score_blue'))
            .maxLines(1)
        } else {
          Text('比赛详情 ›')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
        }
      }
      .width(86)
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_card'))
    .onClick(() => {
      this.pageStack.pushPathByName(RouteName.LOL_MATCH_SCORE, LolApi.navParamOf(m));
    })
  }

  @Builder
  TabButton(label: string, idx: number) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.tabSel === idx ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.tabSel === idx ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
        .maxLines(1)
      Row()
        .width(26)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.tabSel === idx ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
    .onClick(() => {
      this.switchTab(idx);
    })
  }

  @Builder
  TabBarRow() {
    Row() {
      this.TabButton('赛程', 0)
      this.TabButton('LPL赛程', 1)
      this.TabButton('LCK赛程', 2)
    }
    .width('100%')
    .height(44)
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 4 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  ScheduleBody() {
    if (this.currentState() === LoadState.Ready) {
      Refresh({ refreshing: $$this.refreshing }) {
        List({ space: 0, scroller: this.listScroller }) {
          ForEach(this.currentDays(), (day: LolScheduleDay) => {
            ListItem() {
              this.DayHeader(this.dayLabel(day))
            }

            ForEach(day.matches, (m: LolScheduleMatch, mIdx: number) => {
              ListItem() {
                Column() {
                  this.MatchRow(m)
                  Divider().color($r('app.color.divider')).margin({ left: Spacing.lg, right: Spacing.lg })
                }
              }
            }, (m: LolScheduleMatch, mIdx: number) => `${day.dayTime}_${m.matchId}_${mIdx}`)
          }, (day: LolScheduleDay) => `day_${day.dayTime}`)
          ListItem() {
            Text('数据来自虎扑赛事中心 · 点击比赛查看虎扑评分与积分榜')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 16, bottom: 28 })
          }
        }
        .cachedCount(6)
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.bg_page'))
        .scrollBar(BarState.Off)
      }
      .onRefreshing(() => {
        this.loadTab(this.tabSel, true).finally(() => {
          this.refreshing = false;
        });
      })
      .width('100%')
      .layoutWeight(1)
    } else if (this.currentState() === LoadState.Loading) {
      Column() {
        LoadingProgress()
          .width(34)
          .height(34)
          .color($r('app.color.text_tertiary'))
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .backgroundColor($r('app.color.bg_page'))
    } else {
      StateView({
        state: this.currentState(),
        message: '暂无赛事数据',
        onRetry: () => {
          this.loadTab(this.tabSel, true);
        }
      })
        .width('100%')
        .layoutWeight(1)
        .backgroundColor($r('app.color.bg_page'))
    }
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: this.pageTitle })
        this.TabBarRow()
        this.ScheduleBody()
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .backgroundColor($r('app.color.bg_page'))
  }
}
