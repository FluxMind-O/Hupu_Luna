import { FqzbApi, FqzbMatch, FqzbAnchor } from '../network/FqzbApi';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { AppNavBar } from '../views/AppNavBar';

/**
 * 必须直连移动端站点并走 https：
 * www 站点对移动 UA 会 301 到 http://m.fqzb213.com（明文地址），WebView 内会白屏；
 * m 站点只认移动 UA（桌面 UA 会被弹回 http://www）。
 */
const FQZB_BASE: string = 'https://m.fqzb213.com';
/** 原声直播间：站点约定 room_id=888888888，由 match_id/sport_id 定位到本场专属信号 */
const ORIGINAL_ROOM: string = '888888888';

/**
 * 飞球直播（fqzb213.com）可行性测试页。
 * 只展示公开接口返回的赛程与直播间列表，点击后在内嵌 WebView 中打开对方直播间页面。
 */
@Component
export struct FqzbDemoPage {
  @Consume('pageStack') pageStack: NavPathStack;
  /** 1 足球 / 2 篮球 */
  @State sportSel: number = 1;
  @State matches: FqzbMatch[] = [];
  @State state: LoadState = LoadState.Loading;
  private dayTs: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.state = LoadState.Loading;
    try {
      if (this.dayTs === 0) {
        this.dayTs = await FqzbApi.getTodayTs();
      }
      const list: FqzbMatch[] = await FqzbApi.getMatches(this.dayTs, this.sportSel);
      // 只保留进行中的比赛（match_status = 2），已完赛/未开赛均不展示
      const ongoing: FqzbMatch[] = [];
      for (let i: number = 0; i < list.length; i++) {
        if (list[i].status === 2) {
          ongoing.push(list[i]);
        }
      }
      this.matches = ongoing;
      this.state = ongoing.length > 0 ? LoadState.Ready : LoadState.Empty;
    } catch (e) {
      this.state = LoadState.Error;
    }
  }

  private switchSport(sport: number): void {
    if (this.sportSel === sport) {
      return;
    }
    this.sportSel = sport;
    this.load();
  }

  private statusText(status: number): string {
    if (status === 2) {
      return '进行中';
    }
    if (status === 3) {
      return '已结束';
    }
    return '未开始';
  }

  private statusColor(status: number): ResourceColor {
    return status === 2 ? $r('app.color.brand_primary') : $r('app.color.text_tertiary');
  }

  /** 打开对方直播间页面（WebView），不解析播放地址；anchor 为 null 时进本场原声直播 */
  private openRoom(m: FqzbMatch, anchor: FqzbAnchor | null): void {
    const roomId: string = anchor !== null ? anchor.roomId : ORIGINAL_ROOM;
    const url: string =
      `${FQZB_BASE}/broadcast/details?room_id=${roomId}&match_id=${m.matchId}&sport_id=${m.sportId}`;
    const title: string = `${m.homeName} vs ${m.awayName}`;
    this.pageStack.pushPathByName(RouteName.LIVE_WEB, `${url}||${title}`);
  }

  @Builder
  SportTab(label: string, sport: number) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.sportSel === sport ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.sportSel === sport ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      Row()
        .width(36)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.sportSel === sport ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .padding({ left: 4, right: 4 })
    .onClick(() => {
      this.switchSport(sport);
    })
  }

  @Builder
  MatchCard(m: FqzbMatch) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(m.league)
          .fontSize(11)
          .fontColor($r('app.color.text_secondary'))
          .padding({ left: 6, right: 6, top: 2, bottom: 2 })
          .backgroundColor($r('app.color.tag_bg'))
          .borderRadius(8)
        Text(m.matchHour)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
        Blank()
        Text(this.statusText(m.status))
          .fontSize(12)
          .fontColor(this.statusColor(m.status))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Column({ space: 4 }) {
          Text(m.homeName)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(m.awayName)
            .fontSize(15)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 4 }) {
          Text(m.status === 1 ? '-' : `${m.homeScore}`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          Text(m.status === 1 ? '-' : `${m.awayScore}`)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
        }
        .width(48)
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Text('▶')
          .fontSize(11)
          .fontColor($r('app.color.brand_primary'))
        Text('原声直播')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.brand_primary'))
        Text('本场专属信号 · 无主播解说')
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text('进入 ›')
          .fontSize(12)
          .fontColor($r('app.color.brand_primary'))
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .backgroundColor($r('app.color.tag_bg'))
      .borderRadius(Radius.sm)
      .onClick(() => {
        this.openRoom(m, null);
      })

      if (m.anchors.length > 0) {
        Column({ space: 6 }) {
          Text(`主播解说（${m.anchors.length}）`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
          ForEach(m.anchors, (a: FqzbAnchor) => {
            Row({ space: 6 }) {
              Text('·')
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
              Text(a.nickname.length > 0 ? a.nickname : '直播间')
                .fontSize(13)
                .fontColor($r('app.color.text_primary'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .layoutWeight(1)
              Text('进入直播间 ›')
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 7, bottom: 7 })
            .backgroundColor($r('app.color.tag_bg'))
            .borderRadius(Radius.sm)
            .onClick(() => {
              this.openRoom(m, a);
            })
          }, (a: FqzbAnchor) => `${m.matchId}_${a.roomId}`)
        }
        .width('100%')
      }
    }
    .width('100%')
    .padding(Spacing.md)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(Radius.md)
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: '飞球直播 · 实验' })

        Row({ space: 18 }) {
          this.SportTab('足球', 1)
          this.SportTab('篮球', 2)
          Blank()
        }
        .width('100%')
        .padding({ left: Spacing.lg, right: Spacing.lg, top: 4, bottom: 8 })

        if (this.state === LoadState.Ready) {
          List({ space: 10 }) {
            ForEach(this.matches, (m: FqzbMatch) => {
              ListItem() {
                this.MatchCard(m)
              }
            }, (m: FqzbMatch) => `fq_${m.matchId}_${m.anchors.length}`)

            ListItem() {
              Text('可行性测试页：仅展示进行中的比赛，赛程与直播源均来自第三方站点 fqzb213.com，与虎扑无关。\n每场比赛优先对应本场「原声直播」，主播解说为可选项。\n播放由对方页面完成，本应用不解析、不保存任何直播地址。')
                .fontSize(11)
                .lineHeight(17)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 10, bottom: 24 })
            }
          }
          .cachedCount(4)
          .width('100%')
          .layoutWeight(1)
          .padding({ left: Spacing.lg, right: Spacing.lg })
          .scrollBar(BarState.Off)
        } else {
          StateView({
            state: this.state,
            message: this.state === LoadState.Error ? '飞球接口请求失败（域名可能已轮换或网络受限）' : '当前没有进行中的比赛',
            onRetry: () => {
              this.load();
            }
          })
            .width('100%')
            .layoutWeight(1)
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
