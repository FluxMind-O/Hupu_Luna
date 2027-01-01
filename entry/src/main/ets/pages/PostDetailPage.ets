import { HupuApi, PcMainSeed, PcReplyPageResult, ReplyChildrenResult } from '../network/HupuApi';
import { ThreadDetail, ReplyItem, ReplyTextSeg } from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { DetailSkeleton } from '../views/Skeleton';
import { Spacing, FontSize, Radius, RouteName } from '../common/Theme';
import { htmlToText, thumbUrl } from '../common/Utils';
import { compactCount } from '../views/TagChip';
import { FavStore, FavRecord } from '../database/FavStore';
import { CacheStore } from '../database/CacheStore';
import { CachedPayload } from '../database/CacheStore';
import { SessionManager } from '../network/SessionManager';
import { WriteApi } from '../network/WriteApi';
import { display, KeyboardAvoidMode, uiMaterial } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { pasteboard, deviceInfo } from '@kit.BasicServicesKit';
import { AppNavBar } from '../views/AppNavBar';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import { OssUpload } from '../network/OssUpload';
import { HUPU_EMOJIS, HupuEmojiItem, buildReplyContentHtml } from '../common/HupuEmoji';

/** 视频区尺寸（vp） */
class VideoBox {
  w: number = 0;
  h: number = 0;
}

/** 底部悬浮胶囊尺寸（vp）：高度与圆角同步，保持完全胶囊形 */
const CAPSULE_H: number = 45;
const CAPSULE_R: number = CAPSULE_H / 2;
/** 左胶囊宽度（vp）与右侧单项槽位宽度（vp）：四项聚拢居中，不随胶囊宽度拉散 */
const WRITE_CAPSULE_W: number = 130;
const ACTION_ITEM_W: number = 40.5;
/**
 * 毛玻璃模糊半径（vp）：管线按 sigma = radiusPx * 0.57735 + 0.5 换算高斯 sigma，
 * 6.2vp 在 3.5x 密度下 sigma ≈ 13px，背后文字笔画化为柔光雾但保留行间光斑层次。
 */
const CAPSULE_BLUR_RADIUS: number = 6.2;


/** 主评论流四个排序段落标识（与官方 tab 顺序一致：最亮 / 最早 / 最晚 / 楼主） */
const SEG_HOT: string = 'hot';
const SEG_EARLY: string = 'early';
const SEG_LATE: string = 'late';
const SEG_LZ: string = 'lz';
/** 主评论排序栏与段分隔带高度（vp）：二者等高，保证点 tab 跳转后段首条评论正好落在吸顶栏下方 */
const MAIN_SORT_BAR_H: number = 50;
/** 最早段自然下滑自动续页上限（每页 20 条），保证继续下滑能进入「最晚」「楼主」段 */
const EARLY_AUTO_MAX_PAGES: number = 8;
/** 最晚段自然下滑自动续页上限，保证继续下滑能进入「楼主」段 */
const LATE_AUTO_MAX_PAGES: number = 6;

/** 主评论统一信息流的一行：kind 0=评论项 / 1=段分隔带 / 2=空态或状态提示行 */
@Observed
class MainFeedRow {
  key: string = '';
  kind: number = 0;
  section: string = 'hot';
  comment: ReplyItem = new ReplyItem();
  label: string = '';
  hint: string = '';
  showDivider: boolean = false;
}

/** 二级「查看回复」弹窗的一层：支持多层叠放（parentPid 为本层被回复对象，post 为其本体，items 为直接回复） */
@Observed
class ReplySheetLevel {
  key: string = '';
  parentPid: string = '';
  post: ReplyItem | null = null;
  items: ReplyItem[] = [];
  state: LoadState = LoadState.Loading;
  maxpid: string = '';
  hasMore: boolean = false;
  loadingMore: boolean = false;
  /** 层内排序：0=最亮 / 1=最早 */
  sortMode: number = 0;
}

interface MainSegTabParam {
  label: string;
  value: string;
}

/** 头像地址兜底：已带 @ 样式时直接返回，避免叠加 OSS 参数冲突 */
function avatarUrlSafe(url: string): string {
  if (url.length === 0) {
    return '';
  }
  if (url.indexOf('@') >= 0) {
    return url;
  }
  return thumbUrl(url, 120);
}

/** 官方风格单条评论卡片组件（@Prop item 由父组件传入最新值自动刷新） */
@Component
struct ReplyCardView {
  @Prop item: ReplyItem = new ReplyItem();
  @Prop hideReplyLink: boolean = false;
  @Prop busyPid: string = '';
  onOpenSheet: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onLight: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onReply: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onOpenUser: (puid: string) => void = (_puid: string): void => {};
  onOpenViewer: (urls: string[], idx: number) => void = (_urls: string[], _idx: number): void => {};

  @Builder
  RichTextBlock() {
    if (this.item.richSegs.length > 0) {
      Text() {
        ForEach(this.item.richSegs, (seg: ReplyTextSeg, idx: number) => {
          if (seg.kind === 1) {
            ImageSpan(seg.rawfile.length > 0 ? $rawfile(seg.rawfile) : seg.url)
              .width(seg.iconSize)
              .height(seg.iconSize)
              .verticalAlign(ImageSpanAlignment.CENTER)
          } else {
            Span(seg.text)
              .fontSize(15)
              .fontColor($r('app.color.text_primary'))
          }
        }, (seg: ReplyTextSeg, idx: number) => `seg_${idx}_${seg.kind}_${seg.text}_${seg.text.length}`)
      }
      .fontSize(15)
      .lineHeight(23)
      .fontColor($r('app.color.text_primary'))
      .width('100%')
    } else if (this.item.content.length > 0) {
      Text(this.item.content)
        .fontSize(15)
        .lineHeight(23)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
    }
  }

  build() {
    Row({ space: 10 }) {
      Column() {
        if (this.item.userHeader.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: avatarUrlSafe(this.item.userHeader),
              objectFit: ImageFit.Cover,
              border: { radius: 19 }
            }
          })
            .width(38)
            .height(38)
            .onClick(() => {
              this.onOpenUser(this.item.puid);
            })
        } else {
          Column() {
            Text((this.item.userName.length > 0 ? this.item.userName : '虎').substring(0, 1))
              .fontSize(14)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width(38)
          .height(38)
          .borderRadius(19)
          .backgroundColor($r('app.color.tag_bg'))
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .onClick(() => {
            this.onOpenUser(this.item.puid);
          })
        }
      }
      .alignItems(HorizontalAlign.Center)

      Column({ space: 6 }) {
        Column({ space: 3 }) {
          Row({ space: 6 }) {
            Text(this.item.userName.length > 0 ? this.item.userName : '虎扑JR')
              .fontSize(13.5)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 210 })
            if (this.item.isLz) {
              Text('楼主')
                .fontSize(10)
                .fontColor($r('app.color.brand_primary'))
                .padding({ left: 4, right: 4, top: 1, bottom: 1 })
                .border({ width: 1, color: $r('app.color.brand_primary') })
                .borderRadius(3)
            }
          }
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onOpenUser(this.item.puid);
          })

          if ((this.item.createDt + this.item.location).length > 0) {
            Text(`${this.item.createDt}${this.item.location.length > 0 ? ` · ${this.item.location}` : ''}`)
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .maxLines(1)
          }
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')

        // 父回复引用框（仅当本条是回复另一条回复时显示）
        if (this.item.quoteUserName.length > 0 || this.item.quoteContent.length > 0) {
          Column() {
            Text() {
              Span(this.item.quoteUserName.length > 0 ? `${this.item.quoteUserName}: ` : '')
                .fontSize(13)
                .fontColor($r('app.color.score_blue'))
              Span(this.item.quoteContent)
                .fontSize(13)
                .fontColor($r('app.color.text_secondary'))
            }
            .lineHeight(20)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          }
          .width('100%')
          .padding({ left: 10, right: 10, top: 8, bottom: 8 })
          .backgroundColor($r('app.color.tag_bg'))
          .borderRadius(6)
          .margin({ top: 2, bottom: 2 })
        }

        this.RichTextBlock()

        if (this.item.contentImages.length > 0) {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.item.contentImages, (img: string, idx: number) => {
              Image(thumbUrl(img, 360))
                .width(112)
                .height(112)
                .objectFit(ImageFit.Cover)
                .borderRadius(6)
                .backgroundColor($r('app.color.tag_bg'))
                .margin({ right: 6, bottom: 6 })
                .onClick(() => {
                  this.onOpenViewer(this.item.contentImages, idx);
                })
            }, (img: string, idx: number) => `img_${this.item.pid}_${idx}`)
          }
          .width('100%')
          .margin({ top: 2 })
        }

        if (this.item.video.length > 0) {
          Video({ src: this.item.video })
            .width('100%')
            .height(195)
            .borderRadius(Radius.sm)
            .objectFit(ImageFit.Contain)
            .controls(true)
            .autoPlay(false)
            .backgroundColor('#000000')
            .margin({ top: 4 })
        }

        // 「查看N条回复 >」：仅列表项显示；二级弹窗顶部父回复上下文卡隐藏（对齐官方 hidActions）
        if (this.item.replyCount > 0 && !this.hideReplyLink) {
          Text(`查看${this.item.replyCount}条回复 >`)
            .fontSize(13)
            .fontColor($r('app.color.score_blue'))
            .padding({ top: 6, bottom: 2 })
            .onClick(() => {
              this.onOpenSheet(this.item);
            })
        }

        Row({ space: 26 }) {
          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.lightbulb'))
              .fontSize(16)
              .fontColor([this.item.litLocal ? $r('app.color.brand_primary') : $r('app.color.text_secondary')])
            Text(`亮了(${this.item.light})`)
              .fontSize(12)
              .fontColor(this.item.litLocal ? $r('app.color.brand_primary') : $r('app.color.text_secondary'))
          }
          .padding({ top: 4, bottom: 4 })
          .opacity(this.busyPid === this.item.pid ? 0.5 : 1)
          .onClick(() => {
            this.onLight(this.item);
          })

          Row({ space: 5 }) {
            SymbolGlyph($r('sys.symbol.pencil_line'))
              .fontSize(15)
              .fontColor([$r('app.color.text_secondary')])
            Text('回复')
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
          }
          .padding({ top: 4, bottom: 4 })
          .onClick(() => {
            this.onReply(this.item);
          })
        }
        .alignItems(VerticalAlign.Center)
        .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor($r('app.color.bg_card'))
  }
}

/** 主评论信息流列表项组件：@ObjectLink 绑定 @Observed MainFeedRow，原地修改属性即实时刷新 */
@Component
struct MainListRowView {
  @ObjectLink row: MainFeedRow;
  @Prop mainState: LoadState = LoadState.Loading;
  @Prop busyPid: string = '';
  onOpenSheet: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onLight: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onReply: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onOpenUser: (puid: string) => void = (_puid: string): void => {};
  onOpenViewer: (urls: string[], idx: number) => void = (_urls: string[], _idx: number): void => {};
  onRetryMain: () => void = (): void => {};

  build() {
    if (this.row.kind === 0) {
      Column() {
        ReplyCardView({
          item: this.row.comment,
          hideReplyLink: false,
          busyPid: this.busyPid,
          onOpenSheet: this.onOpenSheet,
          onLight: this.onLight,
          onReply: this.onReply,
          onOpenUser: this.onOpenUser,
          onOpenViewer: this.onOpenViewer
        })
        if (this.row.showDivider) {
          Divider().color($r('app.color.divider')).strokeWidth(0.5).margin({ left: 14, right: 14 })
        }
      }
      .width('100%')
      .backgroundColor($r('app.color.bg_card'))
    } else if (this.row.kind === 1) {
      Row() {
        Text(this.row.label)
          .fontSize(12)
          .fontColor($r('app.color.text_secondary'))
        Blank()
        Text(this.row.hint)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .height(MAIN_SORT_BAR_H)
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center)
      .backgroundColor($r('app.color.bg_page'))
    } else {
      Row() {
        Text(this.row.label)
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .padding({ top: 20, bottom: 20 })
      .backgroundColor($r('app.color.bg_card'))
      .onClick(() => {
        if (this.row.key === 'main_footer' && this.mainState === LoadState.Error) {
          this.onRetryMain();
        }
      })
    }
  }
}

/** 单层「查看回复」弹窗组件：@ObjectLink 绑定本层 @Observed lvl，数据到达立即刷新列表 */
@Component
struct ReplySheetView {
  @ObjectLink lvl: ReplySheetLevel;
  @Prop bottomPadVp: number = 0;
  @Prop busyPid: string = '';
  onCloseOne: () => void = (): void => {};
  onCloseAll: () => void = (): void => {};
  onLoadMore: (key: string, reset: boolean) => void = (_key: string, _reset: boolean): void => {};
  onSortChange: (key: string, mode: number) => void = (_key: string, _mode: number): void => {};
  onOpenSheet: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onLight: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onReply: (it: ReplyItem) => void = (_it: ReplyItem): void => {};
  onOpenUser: (puid: string) => void = (_puid: string): void => {};
  onOpenViewer: (urls: string[], idx: number) => void = (_urls: string[], _idx: number): void => {};

  private fallbackPost: ReplyItem = new ReplyItem();

  private postItem(): ReplyItem {
    if (this.lvl.post !== null) {
      return this.lvl.post;
    }
    this.fallbackPost.pid = this.lvl.parentPid;
    return this.fallbackPost;
  }

  private sortedItems(): ReplyItem[] {
    const arr: ReplyItem[] = this.lvl.items.slice();
    if (this.lvl.sortMode === 1) {
      arr.sort((a: ReplyItem, b: ReplyItem): number => {
        const na: number = Number.parseInt(a.pid);
        const nb: number = Number.parseInt(b.pid);
        if (Number.isNaN(na) || Number.isNaN(nb)) {
          return 0;
        }
        return na - nb;
      });
    } else {
      arr.sort((a: ReplyItem, b: ReplyItem): number => b.light - a.light);
    }
    return arr;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.onCloseOne();
        })

      Column() {
        // 顶栏：左 ✕（全部关闭） + 居中「查看回复」 + 右侧占位
        Row() {
          Row() {
            SymbolGlyph($r('sys.symbol.xmark'))
              .fontSize(20)
              .fontColor([$r('app.color.text_secondary')])
          }
          .width(48)
          .height(48)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.onCloseAll();
          })

          Text('查看回复')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .layoutWeight(1)
            .textAlign(TextAlign.Center)

          Row()
            .width(48)
            .height(48)
        }
        .width('100%')
        .height(50)
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_card'))

        List({ space: 0 }) {
          // 1. 顶部父回复上下文卡片（不带「查看N条回复」链接，对齐官方截图）
          ListItem() {
            ReplyCardView({
              item: this.postItem(),
              hideReplyLink: true,
              busyPid: this.busyPid,
              onOpenSheet: this.onOpenSheet,
              onLight: this.onLight,
              onReply: this.onReply,
              onOpenUser: this.onOpenUser,
              onOpenViewer: this.onOpenViewer
            })
          }

          ListItem() {
            Row()
              .width('100%')
              .height(8)
              .backgroundColor($r('app.color.bg_page'))
          }

          // 2. 「全部回复」标题 + 最亮 / 最早 排序
          ListItem() {
            Row() {
              Text('全部回复')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.text_primary'))
              Blank()
              Row() {
                Text('最亮')
                  .fontSize(12)
                  .fontWeight(this.lvl.sortMode === 0 ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.lvl.sortMode === 0 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.lvl.sortMode === 0 ? $r('app.color.seg_active_bg') : Color.Transparent)
                  .borderRadius(3)
                  .onClick(() => {
                    this.onSortChange(this.lvl.key, 0);
                  })
                Text('最早')
                  .fontSize(12)
                  .fontWeight(this.lvl.sortMode === 1 ? FontWeight.Medium : FontWeight.Normal)
                  .fontColor(this.lvl.sortMode === 1 ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
                  .padding({ left: 10, right: 10, top: 4, bottom: 4 })
                  .backgroundColor(this.lvl.sortMode === 1 ? $r('app.color.seg_active_bg') : Color.Transparent)
                  .borderRadius(3)
                  .onClick(() => {
                    this.onSortChange(this.lvl.key, 1);
                  })
              }
              .padding(2)
              .backgroundColor($r('app.color.seg_track_bg'))
              .borderRadius(4)
            }
            .width('100%')
            .padding({ left: 14, right: 14, top: 10, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .backgroundColor($r('app.color.bg_card'))
          }

          // 3. 子回复列表状态区
          if (this.lvl.state === LoadState.Loading && this.lvl.items.length === 0) {
            ListItem() {
              Column({ space: 8 }) {
                LoadingProgress()
                  .width(22)
                  .height(22)
                  .color($r('app.color.text_tertiary'))
                Text('加载回复…')
                  .fontSize(12)
                  .fontColor($r('app.color.text_tertiary'))
              }
              .width('100%')
              .padding({ top: 36, bottom: 36 })
              .justifyContent(FlexAlign.Center)
              .alignItems(HorizontalAlign.Center)
              .backgroundColor($r('app.color.bg_card'))
            }
          } else if (this.lvl.state === LoadState.Error && this.lvl.items.length === 0) {
            ListItem() {
              Text('回复加载失败，点击重试')
                .fontSize(13)
                .fontColor($r('app.color.score_blue'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 32, bottom: 32 })
                .backgroundColor($r('app.color.bg_card'))
                .onClick(() => {
                  this.onLoadMore(this.lvl.key, true);
                })
            }
          } else if (this.lvl.items.length === 0) {
            ListItem() {
              Text('暂无回复，快来抢首评')
                .fontSize(13)
                .fontColor($r('app.color.text_tertiary'))
                .width('100%')
                .textAlign(TextAlign.Center)
                .padding({ top: 32, bottom: 32 })
                .backgroundColor($r('app.color.bg_card'))
            }
          } else {
            ForEach(this.sortedItems(), (it: ReplyItem, idx: number) => {
              ListItem() {
                Column() {
                  ReplyCardView({
                    item: it,
                    hideReplyLink: false,
                    busyPid: this.busyPid,
                    onOpenSheet: this.onOpenSheet,
                    onLight: this.onLight,
                    onReply: this.onReply,
                    onOpenUser: this.onOpenUser,
                    onOpenViewer: this.onOpenViewer
                  })
                  Divider().color($r('app.color.divider')).strokeWidth(0.5).margin({ left: 14, right: 14 })
                }
                .width('100%')
                .backgroundColor($r('app.color.bg_card'))
              }
            }, (it: ReplyItem, idx: number) => `${this.lvl.key}_it_${it.pid}_${it.light}_${it.litLocal}_${idx}`)
          }

          // 4. 分页状态与触底加载
          ListItem() {
            Row({ space: 6 }) {
              if (this.lvl.loadingMore) {
                LoadingProgress().width(16).height(16).color($r('app.color.text_tertiary'))
                Text('加载中…').fontSize(12).fontColor($r('app.color.text_tertiary'))
              } else if (this.lvl.hasMore && this.lvl.items.length > 0) {
                Text('上拉加载更多回复').fontSize(12).fontColor($r('app.color.text_tertiary'))
              } else if (this.lvl.items.length > 0) {
                Text('已展示全部回复').fontSize(12).fontColor($r('app.color.text_tertiary'))
              }
            }
            .width('100%')
            .height(this.lvl.loadingMore || this.lvl.hasMore || this.lvl.items.length > 0 ? 46 : 0)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .backgroundColor($r('app.color.bg_card'))
            .onClick(() => {
              this.onLoadMore(this.lvl.key, false);
            })
          }
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .onReachEnd(() => {
          this.onLoadMore(this.lvl.key, false);
        })

        // 5. 底部「我来评论」输入入口
        Row() {
          Row() {
            Text('我来评论')
              .fontSize(14)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .height(36)
          .padding({ left: 14 })
          .alignItems(VerticalAlign.Center)
          .borderRadius(18)
          .backgroundColor($r('app.color.tag_bg'))
          .onClick(() => {
            const p: ReplyItem = this.postItem();
            this.onReply(p);
          })
        }
        .width('100%')
        .padding({ left: 14, right: 14, top: 8, bottom: this.bottomPadVp })
        .alignItems(VerticalAlign.Center)
        .backgroundColor($r('app.color.bg_card'))
      }
      .width('100%')
      .height('88%')
      .backgroundColor($r('app.color.bg_card'))
      .borderRadius({ topLeft: 16, topRight: 16 })
      .clip(true)
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct PostDetailPage {
  tid: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @State detail: ThreadDetail = new ThreadDetail();
  @State contentText: string = '';
  @State state: LoadState = LoadState.Loading;
  /** 主评论四段原始数据池：最亮 / 最早 / 最晚 / 楼主（rebuildMainFeed 按优先级跨段去重后拼入 mainFeedRows） */
  private poolHot: ReplyItem[] = [];
  private poolEarly: ReplyItem[] = [];
  private poolLate: ReplyItem[] = [];
  private poolLz: ReplyItem[] = [];
  @State mainFeedRows: MainFeedRow[] = [];
  @State mainCommentState: LoadState = LoadState.Loading;
  /** 当前高亮的主评论排序段（点 tab 置位；手动下滑时随所在段落自然切换） */
  @State activeSeg: string = SEG_HOT;
  /** 主评论排序栏滑出屏幕后是否吸顶显示 */
  @State showStickySort: boolean = false;
  @State replyTotal: number = 0;
  @State isFav: boolean = false;

  /** 二级「查看回复」弹窗栈：最后一个是当前最顶层的弹窗，支持层层递进 */
  @State replySheets: ReplySheetLevel[] = [];
  private sheetSeq: number = 0;
  private lastSheetBackAt: number = 0;

  /** 最早段分页状态（PC replies 从第 1 页往后翻） */
  private earlyNextPage: number = 2;
  private earlyTotalPages: number = 1;
  private earlyHasMore: boolean = true;
  private earlyLoading: boolean = false;
  private earlyAutoPages: number = 0;
  /** 最晚段分页状态（PC replies 从总页数往前倒序翻页，每页内再逆序，得到最新→最旧） */
  private lateNextPage: number = 1;
  private lateHasMore: boolean = false;
  private lateLoading: boolean = false;
  private lateAutoPages: number = 0;
  private lateInitialized: boolean = false;
  /** 楼主段分页状态（PC _authorId 过滤页） */
  private lzNextPage: number = 2;
  private lzTotalPages: number = 1;
  private lzHasMore: boolean = false;
  private lzLoading: boolean = false;
  private lzInitialized: boolean = false;
  private threadPuidCache: string = '';
  private mainSeq: number = 0;
  private segMutedUntil: number = 0;
  @State inputText: string = '';
  @State sendingReply: boolean = false;
  @State replyTargetPid: string = '';
  @State replyTargetUser: string = '';
  @State lightingPid: string = '';
  /** 底部导航条避让高度（px），回复栏据此抬高，避免与小白条重叠 */
  @StorageLink('bottomAvoidPx') bottomAvoidPx: number = 0;
  /** 回复框是否聚焦（键盘弹起时贴键盘，不再额外留导航条间距） */
  @State replyInputFocused: boolean = false;
  /** 评论面板放大态：点击右上角放大/缩小按钮切换 */
  @State editorExpanded: boolean = false;
  /** 表情包面板是否展开（展开时收起系统键盘，原位展示官方 28 款表情） */
  @State emojiPanelOpen: boolean = false;
  /** 已上传成功的回复配图 URL 列表 */
  @State replyImages: string[] = [];
  /** 正在上传中的回复配图数量（用于渲染对应数量的上传中占位格） */
  @State uploadingImgCount: number = 0;
  /** 已上传成功的回复视频 URL */
  @State replyVideoUrl: string = '';
  /** 回复视频是否正在上传 */
  @State uploadingVideo: boolean = false;
  /** 输入框当前光标/选区位置（插入表情代号用） */
  private selStart: number = 0;
  private selEnd: number = 0;
  private replyAreaController: TextAreaController = new TextAreaController();
  /** 评论编辑面板：默认收起为悬浮胶囊栏，点「写评论」或楼层「回复」后展开输入框 */
  @State commentEditorOpen: boolean = false;
  /** 主帖点亮本地态（写接口需楼层 pid，主帖点亮仅做本地即时反馈） */
  @State liked: boolean = false;
  /** 分享数（PC 详情页不返回，由 m 站接口补齐；分享成功后本地 +1） */
  @State shareCount: number = 0;
  /** 列表滚动器：评论胶囊可一键回到评论区 */
  private listScroller: Scroller = new Scroller();
  /**
   * 视频帖播放状态。
   * ready=已就绪（隐藏封面）/ playing=播放中 / muted=静音
   * curSec/durSec=进度与总时长（秒）/ scrubbing=拖动进度条中
   */
  @State videoReady: boolean = false;
  /** 是否已真正开始播放过（决定封面何时撤下：自动播放关闭时封面常驻） */
  @State videoStarted: boolean = false;
  @State videoPlaying: boolean = false;
  @State videoMuted: boolean = true;
  @State videoCurSec: number = 0;
  @State videoDurSec: number = 0;
  @State videoScrubbing: boolean = false;
  /** 视频控制器：Video 常驻不销毁，靠它控制播放/暂停/跳转，保住播放进度 */
  private videoController: VideoController = new VideoController();
  /** 静音按钮按下标记：防止点击穿透触发画面暂停 */
  private mutePressed: boolean = false;
  /** 设置项：打开帖子是否自动播放视频 */
  @StorageLink('autoplayPost') @Watch('onAutoplayChanged') autoplayPost: boolean = true;

  /** 关闭"打开帖子自动播放"时立刻暂停正在播的视频（仅暂停，进度保留） */
  onAutoplayChanged(): void {
    if (!this.autoplayPost && this.videoPlaying) {
      this.videoController.pause();
      this.resumeOnShow = false;
    }
  }
  /** 离开页面时是否处于播放中（返回时据此续播） */
  private resumeOnShow: boolean = false;
  /** 内容区宽度缓存（vp，惰性计算） */
  private cachedContentW: number = 0;

  aboutToAppear(): void {
    // 帖子详情页使用 RESIZE 键盘避让：窗口底部直接收缩到键盘上沿，
    // 底部回复面板整体浮在键盘上方完整可见，不会出现 OFFSET 把面板上推只露光标的重叠问题。
    this.initCapsuleMaterial();
    this.setKbResize(true);
    this.loadDetail();
    this.loadMainComments(true);
  }

  aboutToDisappear(): void {
    this.setKbResize(false);
  }

  /** 设置键盘避让模式（异常时静默忽略，不影响基础功能） */
  private setKbResize(enable: boolean): void {
    try {
      this.getUIContext().setKeyboardAvoidMode(enable ? KeyboardAvoidMode.RESIZE : KeyboardAvoidMode.OFFSET);
    } catch (e) {
    }
  }

  /** 底部胶囊统一毛玻璃背景：细模糊化开笔画 + 极薄白纱（深浅色由 glass_bg 自适应） */
  /** 官方系统沉浸光感材质对象：直接在胶囊 Row 上链式 .systemMaterial(...) 生效（不走 AttributeModifier） */
  @State capsuleMaterial: uiMaterial.ImmersiveMaterial | undefined = undefined;

  /** 初始化官方沉浸光感材质（REGULAR 实感玻璃 + 原生投影 + 按压形变 + 白色光感反馈；失败为 undefined 走降级） */
  private initCapsuleMaterial(): void {
    try {
      if (deviceInfo.sdkApiVersion >= 26 && uiMaterial.isImmersiveMaterialSupported()) {
        this.capsuleMaterial = new uiMaterial.ImmersiveMaterial({
          style: uiMaterial.ImmersiveStyle.REGULAR,
          colorInvert: false,
          applyShadow: true,
          interactive: true,
          lightEffect: { color: Color.White }
        });
      } else {
        this.capsuleMaterial = undefined;
      }
    } catch (e) {
      this.capsuleMaterial = undefined;
    }
  }


  private glassEffect(): BackgroundEffectOptions {
    return {
      radius: CAPSULE_BLUR_RADIUS,
      saturation: 1.2,
      brightness: 1.0,
      color: $r('app.color.glass_bg')
    };
  }

  private getCtx(): common.Context {
    return this.getUIContext().getHostContext() as common.Context;
  }

  private async loadDetail(): Promise<void> {
    this.state = LoadState.Loading;
    // 缓存优先：先渲染缓存详情（网络成功后静默替换；失败则保持缓存不白屏）
    await this.renderDetailFromCache();
    // 分享计数与详情并行请求，失败静默降级为 0
    const shareTask: Promise<number> = HupuApi.getThreadShareCount(this.tid).catch(() => 0);
    try {
      const d = await HupuApi.getThreadDetail(this.tid);
      this.applyDetail(d);
      const share: number = await shareTask;
      if (share > 0) {
        this.shareCount = share;
      }
      d.shareCount = share > 0 ? share : d.shareCount;
      this.saveDetailCache(d);
      this.state = LoadState.Ready;
      this.refreshFavState();
    } catch (e) {
      if (this.state !== LoadState.Ready) {
        this.state = LoadState.Error;
      }
    }
  }

  /** 应用详情模型到视图状态 */
  private applyDetail(d: ThreadDetail): void {
    // 播放地址变化（缓存 → 网络最新链接）：重置播放态，等新视频就绪后重新自动播放
    const urlChanged: boolean = d.videoUrl !== this.detail.videoUrl;
    this.detail = d;
    if (d.shareCount > 0) {
      this.shareCount = d.shareCount;
    }
    if (urlChanged) {
      this.videoReady = false;
      this.videoStarted = false;
      this.videoPlaying = false;
      this.videoCurSec = 0;
      this.videoDurSec = 0;
      this.videoScrubbing = false;
    }
    const raw: string = d.content.trim();
    if (raw.length > 0 && raw.charAt(0) === '{') {
      this.contentText = '（本楼包含赛事卡片等富媒体内容，请在虎扑原帖中查看）';
      this.detail.contentImages = [];
    } else {
      this.contentText = htmlToText(d.content);
    }
  }

  /**
   * 缓存详情归一化：旧版本快照无 hasVideo/videoUrl 等新增字段，
   * 直接取用会在渲染期读到 undefined，逐字段兜底。
   */
  private normalizeDetail(raw: ThreadDetail): ThreadDetail {
    const d: ThreadDetail = new ThreadDetail();
    d.tid = raw.tid ?? '';
    d.fid = raw.fid ?? '';
    d.title = raw.title ?? '';
    d.content = raw.content ?? '';
    d.contentImages = raw.contentImages ?? [];
    d.authorName = raw.authorName ?? '';
    d.authorHeader = raw.authorHeader ?? '';
    d.authorPuid = raw.authorPuid ?? '';
    d.forumName = raw.forumName ?? '';
    d.hits = raw.hits ?? 0;
    d.replies = raw.replies ?? 0;
    d.lights = raw.lights ?? 0;
    d.shareCount = raw.shareCount ?? 0;
    d.favCount = raw.favCount ?? 0;
    d.hasVideo = raw.hasVideo === true;
    d.videoUrl = raw.videoUrl ?? '';
    d.videoCover = raw.videoCover ?? '';
    d.videoWidth = raw.videoWidth ?? 0;
    d.videoHeight = raw.videoHeight ?? 0;
    return d;
  }

  /** 内容区宽度（vp）：屏幕宽 - 页面左右 padding（卡片自身 padding 已计入外层） */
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

  /** 视频区尺寸：按原始宽高比计算，高度限幅 160~420vp（超高竖屏反算宽度并居中） */
  private videoBox(): VideoBox {
    const box: VideoBox = new VideoBox();
    const cw: number = this.contentWidthVp();
    let ratio: number = 1.78;
    if (this.detail.videoWidth > 0 && this.detail.videoHeight > 0) {
      ratio = this.detail.videoWidth / this.detail.videoHeight;
    }
    let h: number = cw / ratio;
    let w: number = cw;
    if (h < 160) {
      h = 160;
    }
    if (h > 420) {
      h = 420;
      w = h * ratio;
    }
    box.w = w;
    box.h = h;
    return box;
  }

  /**
   * 点击画面：暂停 / 继续。
   * 走 VideoController 而非切换视频源，暂停后继续从原位置续播（不重头开始）。
   */
  private togglePlay(): void {
    if (this.mutePressed) {
      // 落在静音按钮上：只切静音，不切播放
      return;
    }
    if (this.videoPlaying) {
      this.videoController.pause();
    } else {
      this.videoController.start();
    }
  }

  /** 静音按钮触摸：标记按下态，避免点击穿透触发画面暂停 */
  private onMuteTouch(e: TouchEvent): void {
    if (e.type === TouchType.Down) {
      this.mutePressed = true;
    } else if (e.type === TouchType.Up || e.type === TouchType.Cancel) {
      setTimeout(() => {
        this.mutePressed = false;
      }, 0);
    }
  }

  /** 进度条拖动/点击跳转：拖动期间用本地值，松手才 seek，避免与播放回调打架 */
  private onScrub(value: number, mode: SliderChangeMode): void {
    if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
      this.videoScrubbing = true;
      this.videoCurSec = value;
      return;
    }
    this.videoCurSec = value;
    this.videoController.setCurrentTime(value);
    this.videoScrubbing = false;
  }

  /** 秒 → mm:ss */
  private formatSec(sec: number): string {
    let s: number = Math.floor(sec);
    if (s < 0 || Number.isNaN(s)) {
      s = 0;
    }
    const m: number = Math.floor(s / 60);
    const r: number = s % 60;
    return `${m < 10 ? '0' : ''}${m}:${r < 10 ? '0' : ''}${r}`;
  }

  /** 写详情缓存（fire-and-forget，失败静默） */
  private saveDetailCache(d: ThreadDetail): void {
    CacheStore.put(this.getCtx(), `detail/${this.tid}`, JSON.stringify(d));
  }

  /** 读缓存详情并渲染（缺失或损坏时静默跳过） */
  private async renderDetailFromCache(): Promise<void> {
    let cached: CachedPayload | null = null;
    try {
      cached = await CacheStore.get(this.getCtx(), `detail/${this.tid}`);
    } catch (e) {
    }
    if (cached === null) {
      return;
    }
    try {
      const d = JSON.parse(cached.json) as ThreadDetail;
      if (d && d.title) {
        const norm: ThreadDetail = this.normalizeDetail(d);
        // 视频直链带时效 auth_key（数小时过期），缓存里的链接多数已失效：
        // 缓存阶段不展示视频区，等网络返回最新链接再显示，避免"点了播不动"
        norm.hasVideo = false;
        norm.videoUrl = '';
        this.applyDetail(norm);
        this.state = LoadState.Ready;
        this.refreshFavState();
      }
    } catch (e) {
    }
  }

  private async refreshFavState(): Promise<void> {
    try {
      this.isFav = await FavStore.isFav(this.getCtx(), this.tid);
    } catch (e) {
    }
  }

  /** 楼层/子回复点亮（登录态）；乐观更新计数并同步刷新主列表与所有二级弹窗 */
  private async lightFloor(item: ReplyItem): Promise<void> {
    if (!SessionManager.hasCookie()) {
      this.toastMsg('未登录，请先在设置页登录虎扑账号');
      return;
    }
    if (item.litLocal) {
      this.toastMsg('已点亮过');
      return;
    }
    if (item.puid.length === 0 || this.lightingPid.length > 0) {
      return;
    }
    this.lightingPid = item.pid;
    try {
      const r: number = await WriteApi.lightReply(item.puid, item.pid, this.tid, this.detail.fid);
      if (r === 1) {
        item.light = item.light + 1;
        item.litLocal = true;
        this.toastMsg('已点亮');
      } else {
        item.litLocal = true;
        this.toastMsg('已点亮过');
      }
      this.rebuildMainFeed();
      for (const lv of this.replySheets) {
        if (lv.post !== null && lv.post.pid === item.pid) {
          lv.post = item;
        }
        lv.items = lv.items.slice();
      }
    } catch (e) {
      this.toastMsg((e as Error).message);
    }
    this.lightingPid = '';
  }

  /** 发布按钮可用态：文字或图片或视频任一非空，且无正在上传的附件 */
  private canPublish(): boolean {
    const hasContent: boolean = this.inputText.trim().length > 0 ||
      this.replyImages.length > 0 || this.replyVideoUrl.length > 0;
    const busy: boolean = this.uploadingImgCount > 0 || this.uploadingVideo || this.sendingReply;
    return hasContent && !busy;
  }

  /** 发送回复（支持文字 + 官方表情代号 + 配图 + 视频；replyTargetPid 非空 = 楼中楼） */
  private async sendReply(): Promise<void> {
    if (this.sendingReply) {
      return;
    }
    if (this.uploadingImgCount > 0 || this.uploadingVideo) {
      this.toastMsg('附件仍在上传中，请稍候');
      return;
    }
    if (!this.canPublish()) {
      this.toastMsg('说点什么或添加图片、表情再发布吧');
      return;
    }
    if (!SessionManager.hasCookie()) {
      this.toastMsg('未登录，请先在设置页登录虎扑账号');
      return;
    }
    if (this.detail.fid.length === 0) {
      this.toastMsg('缺少板块信息，无法回复');
      return;
    }
    const targetPid: string = this.replyTargetPid;
    const html: string = buildReplyContentHtml(this.inputText.trim(), this.replyImages);
    this.sendingReply = true;
    try {
      await WriteApi.createReply(this.tid, this.detail.fid, html, targetPid, this.replyVideoUrl, '');
      this.inputText = '';
      this.replyImages = [];
      this.replyVideoUrl = '';
      this.editorExpanded = false;
      this.emojiPanelOpen = false;
      this.commentEditorOpen = false;
      this.replyTargetPid = '';
      this.replyTargetUser = '';
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (e) {
      }
      this.toastMsg('回复成功');
      // 发送成功后刷新楼层列表；若是楼中楼则同时刷新并展开对应楼的子回复
      this.refreshAfterSend(targetPid);
    } catch (e) {
      this.toastMsg((e as Error).message);
    }
    this.sendingReply = false;
  }

  /** 发送成功后静默刷新主评论信息流与当前打开的所有二级弹窗（保留弹窗层级和滚动位置） */
  private async refreshAfterSend(_targetPid: string): Promise<void> {
    this.loadMainComments(true);
    const snapshot: ReplySheetLevel[] = this.replySheets.slice();
    for (const lv of snapshot) {
      await this.reloadSheetInPlace(lv.key);
    }
  }

  /** 原位刷新某一层二级弹窗的数据（不替换 key，不改变其父子层级关系） */
  private async reloadSheetInPlace(key: string): Promise<void> {
    const cur: ReplySheetLevel | undefined = this.findSheetLevel(key);
    if (cur === undefined) {
      return;
    }
    const pid: string = cur.parentPid;
    try {
      const res: ReplyChildrenResult = await HupuApi.getReplyChildren(this.tid, pid, '');
      const items: ReplyItem[] = res.items.slice();
      let hasMore: boolean = res.hasMore;
      let maxpid: string = items.length > 0 ? items[items.length - 1].pid : '';
      // 如果之前已翻过多页，尽力多拉 2 页保持可见深度不回缩
      let extraPages: number = 0;
      while (hasMore && maxpid.length > 0 && extraPages < 2 && items.length >= 15) {
        extraPages++;
        const more: ReplyChildrenResult = await HupuApi.getReplyChildren(this.tid, pid, maxpid);
        let added: number = 0;
        for (const it of more.items) {
          if (!items.some((m: ReplyItem): boolean => m.pid === it.pid)) {
            items.push(it);
            added++;
          }
        }
        if (more.items.length > 0) {
          maxpid = more.items[more.items.length - 1].pid;
        }
        hasMore = more.hasMore && added > 0;
        if (!more.hasMore) {
          break;
        }
      }
      this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
        if (res.post !== null) {
          l.post = res.post;
        }
        l.items = items;
        l.maxpid = maxpid;
        l.hasMore = hasMore;
        l.state = items.length > 0 ? LoadState.Ready : LoadState.Empty;
        l.loadingMore = false;
      });
    } catch (e) {
    }
  }

  private toastMsg(msg: string) {
    this.getUIContext().getPromptAction().showToast({ message: msg });
  }

  private async toggleFav(): Promise<void> {
    const loggedIn: boolean = SessionManager.hasCookie();
    const willFav: boolean = !this.isFav;
    // 云收藏先行（登录态）；失败则不改动本地，保证状态一致
    if (loggedIn) {
      try {
        if (willFav) {
          await WriteApi.collect(this.tid);
        } else {
          await WriteApi.uncollect(this.tid);
        }
      } catch (e) {
        this.toastMsg((e as Error).message);
        return;
      }
    }
    try {
      if (this.isFav) {
        await FavStore.remove(this.getCtx(), this.tid);
        this.isFav = false;
      } else {
        const rec: FavRecord = new FavRecord();
        rec.tid = this.tid;
        rec.title = this.detail.title;
        rec.author = this.detail.authorName;
        rec.forum = this.detail.forumName;
        rec.favTime = Date.now();
        await FavStore.add(this.getCtx(), rec);
        this.isFav = true;
      }
      AppStorage.setOrCreate<number>('favVersion', Date.now());
      if (!loggedIn) {
        this.toastMsg('已存本地收藏（注入 Cookie 可同步云端）');
      }
    } catch (e) {
    }
  }

  /**
   * 加载主评论信息流（最亮 → 最早 → 最晚 → 楼主）：
   * 首屏一次共享 PC 页面同时拿到最亮混排 50 条与最早第 1 页，立即渲染；
   * 最晚段（总页数倒序）、楼主段（楼主 authorId 过滤页）、最早第 2 页随后异步补齐，互不阻塞。
   */
  private async loadMainComments(reload: boolean): Promise<void> {
    if (!reload) {
      this.onMainReachEnd();
      return;
    }
    const seq: number = ++this.mainSeq;
    const keepExisting: boolean = this.mainFeedRows.length > 0;
    this.poolHot = [];
    this.poolEarly = [];
    this.poolLate = [];
    this.poolLz = [];
    this.earlyNextPage = 2;
    this.earlyTotalPages = 1;
    this.earlyHasMore = true;
    this.earlyLoading = false;
    this.earlyAutoPages = 0;
    this.lateNextPage = 1;
    this.lateHasMore = false;
    this.lateLoading = false;
    this.lateAutoPages = 0;
    this.lateInitialized = false;
    this.lzNextPage = 2;
    this.lzTotalPages = 1;
    this.lzHasMore = false;
    this.lzLoading = false;
    this.lzInitialized = false;
    this.threadPuidCache = '';
    this.activeSeg = SEG_HOT;
    this.showStickySort = false;
    if (!keepExisting) {
      this.mainCommentState = LoadState.Loading;
    }
    this.rebuildMainFeed();

    let seed: PcMainSeed;
    try {
      seed = await HupuApi.getPcMainSeed(this.tid);
    } catch (e) {
      if (seq === this.mainSeq && !keepExisting) {
        this.mainCommentState = LoadState.Error;
        this.rebuildMainFeed();
      }
      return;
    }
    if (seq !== this.mainSeq) {
      return;
    }
    this.poolHot = seed.lights.slice();
    this.poolEarly = seed.earlyItems.slice();
    this.earlyTotalPages = seed.totalPages;
    this.earlyHasMore = this.earlyNextPage <= seed.totalPages;
    this.threadPuidCache = seed.threadPuid;
    if (seed.totalCount > 0) {
      this.replyTotal = seed.totalCount;
    }
    this.mainCommentState = (this.poolHot.length + this.poolEarly.length) > 0 ? LoadState.Ready : LoadState.Empty;
    this.rebuildMainFeed();

    // 异步补齐 最晚首页（总页数最后一页）、楼主首页、最早第 2 页（预取）
    this.loadLateInitial(seq);
    this.loadLzPage(1, seq, false);
    this.loadMoreEarly(false);
  }

  /** 最晚段首页：拉取 PC 总页数最后一页并把页内列表反转（最新在前），后续游标往前递减 */
  private async loadLateInitial(seq: number): Promise<void> {
    const totalPages: number = Math.max(1, this.earlyTotalPages);
    this.lateLoading = true;
    try {
      const res: PcReplyPageResult = await HupuApi.getPcFloorPage(this.tid, totalPages, '');
      if (seq !== this.mainSeq) {
        return;
      }
      const rev: ReplyItem[] = res.items.slice().reverse();
      this.poolLate = rev;
      this.lateNextPage = totalPages - 1;
      this.lateHasMore = this.lateNextPage >= 1;
      this.lateInitialized = true;
      this.lateLoading = false;
      this.rebuildMainFeed();
    } catch (e) {
      if (seq === this.mainSeq) {
        this.lateLoading = false;
        this.lateHasMore = false;
        this.lateInitialized = true;
        this.rebuildMainFeed();
      }
    }
  }

  /** 最晚段继续往前翻页（越翻越旧），按时间从新到旧拼接 */
  private async loadMoreLate(fromScroll: boolean): Promise<void> {
    if (this.lateLoading || !this.lateHasMore || this.mainCommentState !== LoadState.Ready) {
      return;
    }
    if (fromScroll && this.lateAutoPages >= LATE_AUTO_MAX_PAGES) {
      return;
    }
    const seq: number = this.mainSeq;
    const page: number = this.lateNextPage;
    this.lateLoading = true;
    try {
      const res: PcReplyPageResult = await HupuApi.getPcFloorPage(this.tid, page, '');
      if (seq !== this.mainSeq) {
        return;
      }
      const rev: ReplyItem[] = res.items.slice().reverse();
      this.poolLate = this.poolLate.concat(rev);
      this.lateNextPage = page - 1;
      this.lateHasMore = this.lateNextPage >= 1 && rev.length > 0;
      if (fromScroll) {
        this.lateAutoPages++;
      }
      this.rebuildMainFeed();
    } catch (e) {
    } finally {
      if (seq === this.mainSeq) {
        this.lateLoading = false;
      }
    }
  }

  /** 最早段往后翻下一页（时间正序） */
  private async loadMoreEarly(fromScroll: boolean): Promise<void> {
    if (this.earlyLoading || !this.earlyHasMore || this.mainCommentState !== LoadState.Ready) {
      return;
    }
    if (fromScroll && this.earlyAutoPages >= EARLY_AUTO_MAX_PAGES) {
      return;
    }
    const seq: number = this.mainSeq;
    const page: number = this.earlyNextPage;
    this.earlyLoading = true;
    this.rebuildMainFeed();
    try {
      const res: PcReplyPageResult = await HupuApi.getPcFloorPage(this.tid, page, '');
      if (seq !== this.mainSeq) {
        return;
      }
      this.poolEarly = this.poolEarly.concat(res.items);
      this.earlyNextPage = page + 1;
      this.earlyTotalPages = res.total > 0 ? res.total : this.earlyTotalPages;
      this.earlyHasMore = this.earlyNextPage <= this.earlyTotalPages && res.items.length > 0;
      if (fromScroll) {
        this.earlyAutoPages++;
      }
      this.rebuildMainFeed();
    } catch (e) {
    } finally {
      if (seq === this.mainSeq) {
        this.earlyLoading = false;
        this.rebuildMainFeed();
      }
    }
  }

  /** 楼主段按页拉取（authorId = 楼主 puid 过滤；附带 isStarter / puid 双重校验） */
  private async loadLzPage(page: number, seq: number, fromScroll: boolean): Promise<void> {
    const puid: string = this.threadPuidCache;
    if (puid.length === 0) {
      if (seq === this.mainSeq) {
        this.lzInitialized = true;
        this.lzHasMore = false;
        this.lzLoading = false;
        this.rebuildMainFeed();
      }
      return;
    }
    this.lzLoading = true;
    try {
      const res: PcReplyPageResult = await HupuApi.getPcFloorPage(this.tid, page, puid);
      if (seq !== this.mainSeq) {
        return;
      }
      const filtered: ReplyItem[] = res.items.filter((it: ReplyItem): boolean => it.isLz || it.puid === puid);
      if (page <= 1) {
        this.poolLz = filtered;
      } else {
        this.poolLz = this.poolLz.concat(filtered);
      }
      this.lzTotalPages = res.total > 0 ? res.total : 1;
      this.lzNextPage = page + 1;
      this.lzHasMore = this.lzNextPage <= this.lzTotalPages && filtered.length > 0;
      this.lzInitialized = true;
      this.lzLoading = false;
      this.rebuildMainFeed();
    } catch (e) {
      if (seq === this.mainSeq) {
        this.lzLoading = false;
        this.lzInitialized = true;
        this.lzHasMore = false;
        this.rebuildMainFeed();
      }
    }
  }

  private async loadMoreLz(): Promise<void> {
    if (this.lzLoading || !this.lzHasMore || this.mainCommentState !== LoadState.Ready) {
      return;
    }
    await this.loadLzPage(this.lzNextPage, this.mainSeq, true);
  }

  /**
   * 按「最亮 → 最早 → 最晚 → 楼主」固定优先级跨段去重拼接信息流（保证无论各段网络先后到达顺序如何，去重结果都一致）。
   */
  private reuseMainRow(oldMap: Map<string, MainFeedRow>, key: string): MainFeedRow {
    const existed: MainFeedRow | undefined = oldMap.get(key);
    if (existed !== undefined) {
      return existed;
    }
    const n: MainFeedRow = new MainFeedRow();
    n.key = key;
    return n;
  }

  private rebuildMainFeed(): void {
    const oldMap: Map<string, MainFeedRow> = new Map<string, MainFeedRow>();
    for (const old of this.mainFeedRows) {
      oldMap.set(old.key, old);
    }
    const used: Set<string> = new Set<string>();
    const rows: MainFeedRow[] = [];
    const pushSeg = (segKey: string, pool: ReplyItem[], title: string, hint: string, emptyLabel: string, ready: boolean): void => {
      const div: MainFeedRow = this.reuseMainRow(oldMap, `div_${segKey}`);
      div.kind = 1;
      div.section = segKey;
      div.label = title;
      div.hint = hint;
      rows.push(div);

      let count: number = 0;
      for (const it of pool) {
        if (it.pid.length === 0 || used.has(it.pid)) {
          continue;
        }
        used.add(it.pid);
        const r: MainFeedRow = this.reuseMainRow(oldMap, `${segKey}_${it.pid}`);
        r.kind = 0;
        r.section = segKey;
        r.comment = it;
        r.showDivider = true;
        rows.push(r);
        count++;
      }
      if (count === 0) {
        const em: MainFeedRow = this.reuseMainRow(oldMap, `empty_${segKey}`);
        em.kind = 2;
        em.section = segKey;
        em.label = ready ? emptyLabel : `${title}加载中…`;
        rows.push(em);
      }
    };

    const hotLoaded: boolean = this.mainCommentState === LoadState.Loading ? false : true;
    if (this.mainCommentState === LoadState.Loading && this.poolHot.length === 0 && this.poolEarly.length === 0) {
      pushSeg(SEG_HOT, this.poolHot, '最亮', '官方亮回复（含子回复）', '暂无亮回复', false);
      pushSeg(SEG_EARLY, this.poolEarly, '最早', '按时间从旧到新', '暂无评论', false);
      pushSeg(SEG_LATE, this.poolLate, '最晚', '按时间从新到旧', '暂无更多独立评论', false);
      pushSeg(SEG_LZ, this.poolLz, '楼主', '仅楼主发言', '楼主暂未回复', false);
    } else {
      pushSeg(SEG_HOT, this.poolHot, '最亮', '官方亮回复（含子回复）', '暂无亮回复', hotLoaded);
      pushSeg(SEG_EARLY, this.poolEarly, '最早', '按时间从旧到新', '暂无更多独立评论', !this.earlyLoading || this.earlyAutoPages >= EARLY_AUTO_MAX_PAGES);
      pushSeg(SEG_LATE, this.poolLate, '最晚', '按时间从新到旧', this.earlyTotalPages <= 1 ? '评论已全部展示在上方最早段' : '暂无更多独立评论', this.lateInitialized && !this.lateLoading);
      pushSeg(SEG_LZ, this.poolLz, '楼主', '仅楼主发言', '楼主暂未回复', this.lzInitialized && !this.lzLoading);
    }

    const foot: MainFeedRow = this.reuseMainRow(oldMap, 'main_footer');
    foot.kind = 3;
    foot.section = this.activeSeg;
    foot.label = this.mainFooterLabel();
    rows.push(foot);
    this.mainFeedRows = rows;
  }

  private mainFooterLabel(): string {
    if (this.mainCommentState === LoadState.Error) {
      return '评论加载失败，点此处重试';
    }
    if (this.mainCommentState === LoadState.Empty) {
      return '暂无回复';
    }
    if (this.lzLoading || this.lateLoading || this.earlyLoading) {
      return '正在加载更多评论…';
    }
    if (!this.lzHasMore && this.lzInitialized && !this.lateHasMore && !this.earlyHasMore) {
      return '已加载全部评论';
    }
    return '继续下滑加载更多';
  }

  /** 点击「最亮 / 最早 / 最晚 / 楼主」tab：不重建数据，平滑滚到对应段分隔带（吸顶栏高度恰好让出段首） */
  private selectMainSeg(seg: string): void {
    this.activeSeg = seg;
    this.segMutedUntil = Date.now() + 650;
    let idx: number = 1;
    for (let i = 0; i < this.mainFeedRows.length; i++) {
      if (this.mainFeedRows[i].section === seg) {
        idx = 2 + i;
        break;
      }
    }
    try {
      this.listScroller.scrollToIndex(idx, true, ScrollAlign.START);
    } catch (e) {
    }
  }

  /** 滚动联动：更新吸顶栏显隐与当前段 tab 高亮，并在接近段尾时自动续页 */
  private onMainScrollIndex(start: number, end: number): void {
    const sticky: boolean = start >= 2 && this.mainFeedRows.length > 0;
    if (sticky !== this.showStickySort) {
      this.showStickySort = sticky;
    }
    if (this.mainFeedRows.length === 0) {
      return;
    }

    if (Date.now() >= this.segMutedUntil) {
      let nextSeg: string = SEG_HOT;
      if (start >= 2) {
        const fi: number = start - 2;
        if (fi >= 0 && fi < this.mainFeedRows.length) {
          nextSeg = this.mainFeedRows[fi].section;
        } else {
          nextSeg = SEG_LZ;
        }
      }
      if (nextSeg !== this.activeSeg) {
        this.activeSeg = nextSeg;
      }

      // 接近当前段末尾时自动分页
      if (this.activeSeg === SEG_EARLY && this.earlyHasMore && !this.earlyLoading && this.earlyAutoPages < EARLY_AUTO_MAX_PAGES) {
        const lastIdx: number = this.lastListIndexOfSection(SEG_EARLY);
        if (lastIdx > 0 && end >= lastIdx - 3) {
          this.loadMoreEarly(true);
        }
      } else if (this.activeSeg === SEG_LATE && this.lateHasMore && !this.lateLoading && this.lateAutoPages < LATE_AUTO_MAX_PAGES) {
        const lastIdx: number = this.lastListIndexOfSection(SEG_LATE);
        if (lastIdx > 0 && end >= lastIdx - 3) {
          this.loadMoreLate(true);
        }
      }
    }
  }

  private lastListIndexOfSection(seg: string): number {
    for (let i = this.mainFeedRows.length - 1; i >= 0; i--) {
      if (this.mainFeedRows[i].section === seg && this.mainFeedRows[i].kind !== 1) {
        return 2 + i;
      }
    }
    return -1;
  }

  private onMainReachEnd(): void {
    if (this.mainCommentState !== LoadState.Ready) {
      return;
    }
    if (this.lzHasMore && !this.lzLoading) {
      this.loadMoreLz();
    } else if (this.lateHasMore && !this.lateLoading) {
      this.loadMoreLate(false);
    } else if (this.earlyHasMore && !this.earlyLoading) {
      this.loadMoreEarly(false);
    }
  }

  /** 打开图片查看器 */
  private openViewer(urls: string[], index: number): void {
    if (urls.length === 0) {
      return;
    }
    const param: string = `${index}||${urls.join('|')}`;
    this.pageStack.pushPathByName(RouteName.IMAGE_VIEWER, param);
  }

  /** 点击评论头像/昵称 → 他人个人主页（puid 缺失时提示，不跳无效页） */
  private openUserSpace(puid: string): void {
    if (puid.length === 0) {
      this.toastMsg('无法获取该用户信息');
      return;
    }
    this.pageStack.pushPathByName(RouteName.USER_SPACE, puid);
  }

  /**
   * 头像地址：PC 站返回的头像 URL 多自带 `@150h_150w_2e` 缩略样式，
   * 再叠加 thumbUrl 的 `?x-oss-process=` 会参数冲突，故已带样式时直接用。
   */
  private avatarUrl(url: string): string {
    if (url.length === 0) {
      return '';
    }
    if (url.indexOf('@') >= 0) {
      return url;
    }
    return thumbUrl(url, 120);
  }

  /* ---------------- 二级「查看回复」多层弹窗栈 ---------------- */

  /** 点开「查看N条回复」：在当前最上层之上再叠一层弹窗（层层递进），并立即拉取子回复 */
  private openReplySheet(item: ReplyItem): void {
    if (item.pid.length === 0) {
      return;
    }
    this.sheetSeq++;
    const lvl: ReplySheetLevel = new ReplySheetLevel();
    lvl.key = `rsheet_${this.sheetSeq}`;
    lvl.parentPid = item.pid;
    // 先用已有点击项立即渲染父回复上下文，网络返回后用服务端最新 post 替换
    lvl.post = item;
    lvl.state = LoadState.Loading;
    lvl.sortMode = 0;
    this.replySheets = this.replySheets.concat([lvl]);
    this.loadSheetLevel(lvl.key, true);
  }

  /** 侧边返回 / 返回键：每次只关闭最顶上一层二级弹窗（带 260ms 去抖防止一次手势连关两层） */
  private closeTopReplySheet(): void {
    const now: number = Date.now();
    if (now - this.lastSheetBackAt < 260) {
      return;
    }
    this.lastSheetBackAt = now;
    if (this.replySheets.length > 0) {
      this.replySheets = this.replySheets.slice(0, this.replySheets.length - 1);
    }
  }

  /** 点左上角 ✕：一次性关闭总体的全部二级弹窗回到帖子主列表 */
  private closeAllReplySheets(): void {
    this.lastSheetBackAt = Date.now() + 260;
    this.replySheets = [];
  }

  private findSheetLevel(key: string): ReplySheetLevel | undefined {
    for (const l of this.replySheets) {
      if (l.key === key) {
        return l;
      }
    }
    return undefined;
  }

  /** 原地修改 @Observed 弹窗层实例的属性：ReplySheetView 通过 @ObjectLink 实时订阅属性变更 */
  private updateSheetLevel(key: string, updater: (l: ReplySheetLevel) => void): void {
    for (const l of this.replySheets) {
      if (l.key === key) {
        updater(l);
        return;
      }
    }
  }

  private async loadSheetLevel(key: string, reset: boolean): Promise<void> {
    const cur: ReplySheetLevel | undefined = this.findSheetLevel(key);
    if (cur === undefined) {
      return;
    }
    if (reset) {
      if (cur.state !== LoadState.Ready) {
        this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
          l.state = LoadState.Loading;
        });
      }
    } else {
      if (cur.loadingMore || !cur.hasMore || cur.state !== LoadState.Ready) {
        return;
      }
      this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
        l.loadingMore = true;
      });
    }
    const parentPid: string = cur.parentPid;
    const cursor: string = reset ? '' : cur.maxpid;
    try {
      const res: ReplyChildrenResult = await HupuApi.getReplyChildren(this.tid, parentPid, cursor);
      if (this.findSheetLevel(key) === undefined) {
        return;
      }
      this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
        if (res.post !== null) {
          l.post = res.post;
        }
        if (reset) {
          l.items = res.items.slice();
          l.maxpid = res.items.length > 0 ? res.items[res.items.length - 1].pid : '';
          l.hasMore = res.hasMore && res.items.length > 0;
          l.state = l.items.length > 0 ? LoadState.Ready : LoadState.Empty;
        } else {
          const merged: ReplyItem[] = l.items.slice();
          let added: number = 0;
          for (const it of res.items) {
            let dup: boolean = false;
            for (const m of merged) {
              if (m.pid === it.pid) {
                dup = true;
                break;
              }
            }
            if (!dup) {
              merged.push(it);
              added++;
            }
          }
          l.items = merged;
          if (res.items.length > 0) {
            l.maxpid = res.items[res.items.length - 1].pid;
          }
          l.hasMore = res.hasMore && added > 0;
        }
        l.loadingMore = false;
      });
    } catch (e) {
      this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
        l.loadingMore = false;
        if (l.items.length === 0) {
          l.state = LoadState.Error;
        }
      });
    }
  }

  private selectSheetSort(key: string, mode: number): void {
    this.updateSheetLevel(key, (l: ReplySheetLevel): void => {
      l.sortMode = mode;
    });
  }

  /**
   * 正文视频区：进入自动播放（静音），底部静音开关 + 进度条 + 时间。
   * 关键：Video 组件**常驻不销毁**，暂停/继续一律走 VideoController，
   * 避免组件重建导致"暂停后再播放从头开始"。
   */
  @Builder
  VideoCard() {
    Column() {
      Stack({ alignContent: Alignment.Bottom }) {
        Video({ src: this.detail.videoUrl, controller: this.videoController })
          .autoPlay(this.autoplayPost)
          .muted(this.videoMuted)
          .loop(true)
          .controls(false)
          .objectFit(ImageFit.Cover)
          .width('100%')
          .height('100%')
          .onStart(() => {
            this.videoStarted = true;
            this.videoPlaying = true;
          })
          .onPause(() => {
            this.videoPlaying = false;
          })
          .onPrepared((e: PreparedInfo) => {
            this.videoReady = true;
            if (e.duration > 0) {
              this.videoDurSec = e.duration;
            }
          })
          .onUpdate((e: PlaybackInfo) => {
            // 拖动进度条期间不由播放回调覆盖显示值
            if (!this.videoScrubbing) {
              this.videoCurSec = e.time;
            }
          })
          .onClick(() => {
            this.togglePlay();
          })

        // 封面层：首次播放前（含自动播放关闭时）常驻，避免黑屏/露出冻结首帧；
        // 播放开始后撤下，之后暂停也不再回弹封面
        if (!this.videoStarted) {
          Stack({ alignContent: Alignment.Center }) {
            if (this.detail.videoCover.length > 0) {
              Image(thumbUrl(this.detail.videoCover, 720))
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Cover)
            } else {
              Column()
                .width('100%')
                .height('100%')
                .backgroundColor('#000000')
            }
            // 未播放态给一个播放按钮提示（点击由 Video 的 onClick 统一处理）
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
          }
          .width('100%')
          .height('100%')
          .hitTestBehavior(HitTestMode.Transparent)
        }

        // 底部控件条：静音 + 当前时间 + 进度条 + 总时长（起播后显示，封面态不叠加空进度）
        if (this.videoReady && this.videoStarted) {
          Row({ space: 8 }) {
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

            Text(this.formatSec(this.videoCurSec))
              .fontSize(11)
              .fontColor(Color.White)

            Slider({
              value: this.videoCurSec,
              min: 0,
              max: this.videoDurSec > 0 ? this.videoDurSec : 1,
              step: 0.1,
              style: SliderStyle.OutSet
            })
              .layoutWeight(1)
              .trackThickness(3)
              .trackColor('#4DFFFFFF')
              .selectedColor($r('app.color.brand_primary'))
              .blockColor(Color.White)
              .onChange((value: number, mode: SliderChangeMode) => {
                this.onScrub(value, mode);
              })

            Text(this.formatSec(this.videoDurSec))
              .fontSize(11)
              .fontColor(Color.White)
          }
          .width('100%')
          .padding({ left: 10, right: 14, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .backgroundColor('#66000000')
        }
      }
      .width(this.videoBox().w)
      .height(this.videoBox().h)
      .borderRadius(Radius.sm)
      .clip(true)
      .backgroundColor('#000000')
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  HeaderCard() {
    Column({ space: 10 }) {
      Text(this.detail.title)
        .fontSize(FontSize.headline)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
      Row({ space: 10 }) {
        if (this.detail.authorHeader.length > 0) {
          ImageKnifeComponent({
            imageKnifeOption: {
              loadSrc: this.avatarUrl(this.detail.authorHeader),
              objectFit: ImageFit.Cover,
              border: { radius: 18 }
            }
          })
            .width(36)
            .height(36)
            .onClick(() => {
              this.openUserSpace(this.detail.authorPuid);
            })
        }
        Column({ space: 4 }) {
          Row({ space: 8 }) {
            if (this.detail.forumName.length > 0) {
              Text(this.detail.forumName)
                .fontSize(11)
                .fontColor($r('app.color.brand_primary'))
                .maxLines(1)
            }
            Text(this.detail.authorName)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
          }
          .width('100%')
          .onClick(() => {
            this.openUserSpace(this.detail.authorPuid);
          })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)
        Text(`${compactCount(this.detail.hits)} 阅读`)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.contentText)
        .fontSize(16)
        .lineHeight(26)
        .fontColor($r('app.color.text_primary'))
        .width('100%')

      // 视频帖：正文下方展示播放区（PC 站详情提供 video/videoCover）
      if (this.detail.hasVideo && this.detail.videoUrl.length > 0) {
        this.VideoCard()
      }

      ForEach(this.detail.contentImages, (img: string, idx: number) => {
        Image(thumbUrl(img, 720))
          .width('100%')
          .objectFit(ImageFit.Contain)
          .borderRadius(Radius.sm)
          .backgroundColor($r('app.color.tag_bg'))
          .onClick(() => {
            this.openViewer(this.detail.contentImages, idx);
          })
      }, (img: string, idx: number) => `cimg_${idx}_${img}`)

    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(Spacing.lg)
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius(Radius.md)
  }



  @Builder
  MainSegTab($$: MainSegTabParam) {
    Text($$.label)
      .fontSize(12)
      .fontWeight(this.activeSeg === $$.value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.activeSeg === $$.value ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      .textAlign(TextAlign.Center)
      .padding({ left: 11, right: 11, top: 5, bottom: 5 })
      .backgroundColor(this.activeSeg === $$.value ? $r('app.color.seg_active_bg') : Color.Transparent)
      .borderRadius(3)
      .onClick(() => {
        this.selectMainSeg($$.value);
      })
  }

  /** 主评论排序栏（复用在流内标题行与吸顶覆盖栏）：左侧标题 + 右侧 最亮/最早/最晚/楼主 四段 tab */
  @Builder
  MainSortHeaderBar() {
    Row() {
      Text('这些回复亮了')
        .fontSize(15.5)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)

      Blank()

      Row() {
        this.MainSegTab({ label: '最亮', value: SEG_HOT })
        this.MainSegTab({ label: '最早', value: SEG_EARLY })
        this.MainSegTab({ label: '最晚', value: SEG_LATE })
        this.MainSegTab({ label: '楼主', value: SEG_LZ })
      }
      .padding(2)
      .backgroundColor($r('app.color.seg_track_bg'))
      .borderRadius(4)
    }
    .width('100%')
    .height(MAIN_SORT_BAR_H)
    .padding({ left: 14, right: 14 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor($r('app.color.bg_card'))
  }

  /** 底部回复栏避让距离（vp）：胶囊下沿落在系统导航避让区上沿，更贴近底部 */
  private replyBarBottomPad(): number {
    // 键盘弹起（输入框聚焦）时窗口已避让键盘，再加导航条间距会离键盘太远
    if (this.replyInputFocused) {
      return 10;
    }
    let safe: number = 0;
    try {
      safe = px2vp(this.bottomAvoidPx);
    } catch (e) {
    }
    if (Number.isNaN(safe) || safe < 0) {
      safe = 0;
    }
    return safe > 0 ? safe : 12;
  }

  /** 列表底部留白：让出悬浮胶囊栏（胶囊 + 上方 10 + 底部避让）的高度 */
  private listBottomInset(): number {
    return CAPSULE_H + 10 + this.replyBarBottomPad() + 12;
  }

  /** 聚焦输入框并唤起系统键盘（同时收起表情面板） */
  private focusReplyInput(): void {
    this.emojiPanelOpen = false;
    try {
      this.getUIContext().getFocusController().requestFocus('replyInput');
    } catch (e) {
    }
  }

  /** 展开评论输入面板（回复楼层时带目标），弹出官方风格面板并自动弹起键盘 */
  private openCommentEditor(pid: string, userName: string): void {
    this.replyTargetPid = pid;
    this.replyTargetUser = userName;
    this.commentEditorOpen = true;
    this.editorExpanded = false;
    this.emojiPanelOpen = false;
    this.selStart = this.inputText.length;
    this.selEnd = this.inputText.length;
    setTimeout(() => {
      this.focusReplyInput();
    }, 60);
  }

  /** 收起评论输入面板：清目标与草稿附件、收键盘、恢复悬浮胶囊栏 */
  private closeCommentEditor(): void {
    this.commentEditorOpen = false;
    this.editorExpanded = false;
    this.emojiPanelOpen = false;
    this.replyTargetPid = '';
    this.replyTargetUser = '';
    this.inputText = '';
    this.replyImages = [];
    this.replyVideoUrl = '';
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (e) {
    }
  }

  /** 切换表情面板与系统键盘 */
  private toggleEmojiPanel(): void {
    if (this.emojiPanelOpen) {
      this.emojiPanelOpen = false;
      setTimeout(() => {
        this.focusReplyInput();
      }, 60);
    } else {
      this.emojiPanelOpen = true;
      try {
        this.getUIContext().getFocusController().clearFocus();
      } catch (e) {
      }
    }
  }

  /** 在当前光标处插入官方表情文本代号（如 [狗头]），官方服务端与前端原生解析 */
  private insertEmoji(em: HupuEmojiItem): void {
    const len: number = this.inputText.length;
    const s: number = Math.max(0, Math.min(this.selStart, len));
    const e: number = Math.max(s, Math.min(this.selEnd, len));
    this.inputText = this.inputText.substring(0, s) + em.code + this.inputText.substring(e);
    this.selStart = s + em.code.length;
    this.selEnd = this.selStart;
    try {
      this.replyAreaController.caretPosition(this.selStart);
    } catch (err) {
    }
  }

  private extOf(uri: string, defExt: string): string {
    const qIdx: number = uri.indexOf('?');
    const clean: string = qIdx >= 0 ? uri.substring(0, qIdx) : uri;
    const dot: number = clean.lastIndexOf('.');
    if (dot < 0) {
      return defExt;
    }
    const e: string = clean.substring(dot + 1).toLowerCase();
    return e.length > 0 && e.length <= 5 ? e : defExt;
  }

  private mimeOf(ext: string): string {
    if (ext === 'jpg' || ext === 'jpeg') {
      return 'image/jpeg';
    }
    if (ext === 'gif') {
      return 'image/gif';
    }
    if (ext === 'webp') {
      return 'image/webp';
    }
    if (ext === 'png') {
      return 'image/png';
    }
    if (ext === 'mov') {
      return 'video/quicktime';
    }
    return 'video/mp4';
  }

  private readLocalFile(uri: string): Uint8Array {
    const file: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    try {
      const size: number = fileIo.statSync(file.fd).size;
      const buf: ArrayBuffer = new ArrayBuffer(size);
      fileIo.readSync(file.fd, buf);
      return new Uint8Array(buf);
    } finally {
      fileIo.closeSync(file);
    }
  }

  /** 选择并并行上传回复图片（官方 reply-oss 图床，最多 9 张，单张 15MB 以内） */
  private async pickAndUploadReplyImages(): Promise<void> {
    if (!SessionManager.hasCookie()) {
      this.toastMsg('请先登录虎扑账号后再添加图片');
      return;
    }
    const remain: number = 9 - (this.replyImages.length + this.uploadingImgCount);
    if (remain <= 0) {
      this.toastMsg('最多添加 9 张图片');
      return;
    }
    let uris: string[] = [];
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const opts: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE;
      opts.maxSelectNumber = remain;
      const res: photoAccessHelper.PhotoSelectResult = await picker.select(opts);
      uris = res.photoUris ?? [];
    } catch (e) {
      return;
    }
    if (uris.length === 0) {
      return;
    }
    this.emojiPanelOpen = false;
    for (const uri of uris) {
      this.uploadOneReplyImage(uri);
    }
  }

  private async uploadOneReplyImage(uri: string): Promise<void> {
    this.uploadingImgCount = this.uploadingImgCount + 1;
    try {
      const ext: string = this.extOf(uri, 'jpg');
      const data: Uint8Array = this.readLocalFile(uri);
      if (data.length > 15 * 1024 * 1024) {
        this.toastMsg('单张图片不能超过 15MB');
        return;
      }
      const url: string = await OssUpload.uploadReplyImage(data, ext, this.mimeOf(ext));
      this.replyImages = this.replyImages.concat([url]);
    } catch (e) {
      this.toastMsg(e instanceof Error ? e.message : '图片上传失败');
    } finally {
      this.uploadingImgCount = Math.max(0, this.uploadingImgCount - 1);
    }
  }

  private removeReplyImage(index: number): void {
    const arr: string[] = [];
    for (let i = 0; i < this.replyImages.length; i++) {
      if (i !== index) {
        arr.push(this.replyImages[i]);
      }
    }
    this.replyImages = arr;
  }

  /** 选择并上传回复视频（官方视频图床，单条回复最多 1 个、60MB 以内） */
  private async pickAndUploadReplyVideo(): Promise<void> {
    if (!SessionManager.hasCookie()) {
      this.toastMsg('请先登录虎扑账号后再添加视频');
      return;
    }
    if (this.uploadingVideo || this.replyVideoUrl.length > 0) {
      this.toastMsg('最多添加 1 个视频，可点视频右上角删除后重选');
      return;
    }
    let uris: string[] = [];
    try {
      const picker: photoAccessHelper.PhotoViewPicker = new photoAccessHelper.PhotoViewPicker();
      const opts: photoAccessHelper.PhotoSelectOptions = new photoAccessHelper.PhotoSelectOptions();
      opts.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE;
      opts.maxSelectNumber = 1;
      const res: photoAccessHelper.PhotoSelectResult = await picker.select(opts);
      uris = res.photoUris ?? [];
    } catch (e) {
      return;
    }
    if (uris.length === 0) {
      return;
    }
    const uri: string = uris[0];
    this.emojiPanelOpen = false;
    this.uploadingVideo = true;
    try {
      const f: fileIo.File = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
      let size: number = 0;
      try {
        size = fileIo.statSync(f.fd).size;
      } finally {
        fileIo.closeSync(f);
      }
      if (size > 60 * 1024 * 1024) {
        this.toastMsg('视频过大（暂支持 60MB 以内），请选择更小的视频');
        this.uploadingVideo = false;
        return;
      }
      const ext: string = this.extOf(uri, 'mp4');
      const data: Uint8Array = this.readLocalFile(uri);
      const url: string = await OssUpload.uploadVideo(data, ext, this.mimeOf(ext));
      this.replyVideoUrl = url;
      this.toastMsg('视频已上传，点「发布」发送');
    } catch (e) {
      this.toastMsg(e instanceof Error ? e.message : '视频上传失败');
    } finally {
      this.uploadingVideo = false;
    }
  }

  /** 主帖点亮：写接口需楼层 pid，这里做本地即时反馈（图标实心 + 计数 +1） */
  private toggleLike(): void {
    this.liked = !this.liked;
  }

  /** 评论数胶囊：平滑滚动到「全部回复」标题 */
  private jumpToReplies(): void {
    try {
      this.listScroller.scrollToIndex(1, true, ScrollAlign.START);
    } catch (e) {
    }
  }

  /** 分享：复制帖子标题与 PC 原帖链接到剪贴板 */
  private shareThread(): void {
    try {
      const text: string = `${this.detail.title} https://bbs.hupu.com/${this.tid}.html`;
      const data = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, text);
      pasteboard.getSystemPasteboard().setData(data).then(() => {
        this.shareCount = this.shareCount + 1;
        this.toastMsg('帖子链接已复制，可粘贴分享');
      }).catch(() => {
        this.toastMsg('复制失败');
      });
    } catch (e) {
      this.toastMsg('复制失败');
    }
  }

  /** 右侧胶囊项图标（系统 SymbolGlyph）：kind 0=点亮 2=收藏 3=分享（评论为组合图标） */
  private actionIcon(kind: number): Resource {
    if (kind === 0) {
      return this.liked ? $r('sys.symbol.hand_thumbsup_fill') : $r('sys.symbol.hand_thumbsup');
    }
    if (kind === 2) {
      return this.isFav ? $r('sys.symbol.star_fill') : $r('sys.symbol.star');
    }
    return $r('sys.symbol.share');
  }

  /** 右侧胶囊项文案：内部直接读状态，避免 @Builder 按值传参导致状态变化不刷新 */
  private actionLabel(kind: number): string {
    if (kind === 0) {
      return compactCount(this.detail.lights + (this.liked ? 1 : 0));
    }
    if (kind === 1) {
      return compactCount(this.replyTotal > 0 ? this.replyTotal : this.detail.replies);
    }
    if (kind === 2) {
      return compactCount(this.detail.favCount + (this.isFav ? 1 : 0));
    }
    return compactCount(this.shareCount);
  }

  /**
   * 评论图标：正圆细环 + 居中两条短横线（首略长、次略短），无外凸尾巴，
   * 外框占位 20×20vp 与其余 SymbolGlyph 严格对齐垂直中心。
   */
  @Builder
  CommentGlyph() {
    Stack({ alignContent: Alignment.Center }) {
      Row()
        .width(18)
        .height(18)
        .borderRadius(9)
        .border({ width: 1.5, color: $r('app.color.glass_fg') })
      Column({ space: 2.4 }) {
        Row()
          .width(8.5)
          .height(1.4)
          .borderRadius(0.7)
          .backgroundColor($r('app.color.glass_fg'))
        Row()
          .width(7.5)
          .height(1.4)
          .borderRadius(0.7)
          .backgroundColor($r('app.color.glass_fg'))
      }
      .alignItems(HorizontalAlign.Center)
    }
    .width(20)
    .height(20)
    .offset({ y: 0.8 })
  }

  /** 右侧胶囊项图标：统一 20vp 字号 / 占位，保证四项图标大小与基线一致 */
  @Builder
  ActionGlyph(kind: number) {
    if (kind === 1) {
      this.CommentGlyph()
    } else {
      SymbolGlyph(this.actionIcon(kind))
        .fontSize(20)
        .fontColor([$r('app.color.glass_fg')])
    }
  }

  /**
   * 右侧胶囊单项：图标在上 + 数字在下，固定 40.5vp 槽宽，
   * 四项整体在右胶囊内居中聚拢，不再随屏宽拉散。
   */
  @Builder
  ActionButton(kind: number) {
    Column({ space: 2.5 }) {
      this.ActionGlyph(kind)
      Text(this.actionLabel(kind))
        .fontSize(10)
        .lineHeight(12)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.glass_fg'))
        .maxLines(1)
    }
    .width(ACTION_ITEM_W)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .stateStyles({
      normal: {
        .opacity(1)
      },
      pressed: {
        .opacity(0.85)
      }
    })
    .onClick(() => {
      if (kind === 0) {
        this.toggleLike();
      } else if (kind === 1) {
        this.jumpToReplies();
      } else if (kind === 2) {
        this.toggleFav();
      } else {
        this.shareThread();
      }
    })
  }

  /** 左胶囊内部图标与文案（两种材质分支共用） */
  @Builder
  WriteCapsuleInner() {
    Row({ space: 3 }) {
      SymbolGlyph($r('sys.symbol.pencil_line_1'))
        .fontSize(21.5)
        .fontColor([$r('app.color.glass_fg')])
      Text('写评论')
        .fontSize(14)
        .lineHeight(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.glass_fg'))
        .maxLines(1)
    }
    .width('100%')
    .height('100%')
    .padding({ left: 14 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.Start)
  }

  /** 右胶囊内部四项（两种材质分支共用） */
  @Builder
  ActionCapsuleInner() {
    Row() {
      this.ActionButton(0)
      this.ActionButton(1)
      this.ActionButton(2)
      this.ActionButton(3)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  /** 左胶囊：支持时直接挂载官方系统沉浸光感材质（不叠任何自绘背景/阴影），不支持时走自绘毛玻璃降级 */
  @Builder
  WriteCapsule() {
    if (this.capsuleMaterial !== undefined) {
      Row() {
        this.WriteCapsuleInner()
      }
      .width(WRITE_CAPSULE_W)
      .height(CAPSULE_H)
      .backgroundColor(Color.Transparent)
      .borderRadius(CAPSULE_R)
      .systemMaterial(this.capsuleMaterial)
      .onClick(() => {
        this.openCommentEditor('', '');
      })
    } else {
      Row() {
        this.WriteCapsuleInner()
      }
      .width(WRITE_CAPSULE_W)
      .height(CAPSULE_H)
      .backgroundEffect(this.glassEffect())
      .borderRadius(CAPSULE_R)
      .shadow({ radius: 14, color: $r('app.color.glass_shadow'), offsetX: 0, offsetY: 4 })
      .onClick(() => {
        this.openCommentEditor('', '');
      })
    }
  }

  /** 右胶囊：点亮 / 评论 / 收藏 / 分享，系统原生沉浸光感材质 + 降级分支 */
  @Builder
  ActionCapsule() {
    if (this.capsuleMaterial !== undefined) {
      Row() {
        this.ActionCapsuleInner()
      }
      .layoutWeight(1)
      .height(CAPSULE_H)
      .backgroundColor(Color.Transparent)
      .borderRadius(CAPSULE_R)
      .systemMaterial(this.capsuleMaterial)
    } else {
      Row() {
        this.ActionCapsuleInner()
      }
      .layoutWeight(1)
      .height(CAPSULE_H)
      .backgroundEffect(this.glassEffect())
      .borderRadius(CAPSULE_R)
      .shadow({ radius: 14, color: $r('app.color.glass_shadow'), offsetX: 0, offsetY: 4 })
    }
  }

  private uploadingTileIndexes(): number[] {
    const arr: number[] = [];
    for (let i: number = 0; i < this.uploadingImgCount; i++) {
      arr.push(i);
    }
    return arr;
  }

  /** 仅展开表情面板（键盘收起）时给底部小白条留出安全区；其余时刻贴底不留跳变间距 */
  private sheetBottomPad(): number {
    if (!this.emojiPanelOpen) {
      return 0;
    }
    let safe: number = 0;
    try {
      safe = px2vp(this.bottomAvoidPx);
    } catch (e) {
    }
    if (Number.isNaN(safe) || safe < 0) {
      safe = 0;
    }
    return safe > 0 ? safe : 10;
  }

  /** 已选媒体预览条（上传完成缩略图 + 上传中转圈占位 + 删除角标 + 视频缩略块） */
  @Builder
  MediaPreviewStrip() {
    Scroll() {
      Row({ space: 8 }) {
        ForEach(this.replyImages, (url: string, idx: number) => {
          Stack({ alignContent: Alignment.TopEnd }) {
            Image(thumbUrl(url, 200))
              .width(62)
              .height(62)
              .objectFit(ImageFit.Cover)
              .borderRadius(5)
              .backgroundColor($r('app.color.bg_card'))
              .onClick(() => {
                this.openViewer(this.replyImages, idx);
              })
            Row() {
              SymbolGlyph($r('sys.symbol.xmark'))
                .fontSize(10)
                .fontColor([Color.White])
            }
            .width(18)
            .height(18)
            .justifyContent(FlexAlign.Center)
            .borderRadius(9)
            .backgroundColor('#B3000000')
            .margin({ top: 3, right: 3 })
            .hitTestBehavior(HitTestMode.Block)
            .onClick(() => {
              this.removeReplyImage(idx);
            })
          }
          .width(62)
          .height(62)
        }, (url: string, idx: number) => `rimg_up_${idx}_${url}`)

        ForEach(this.uploadingTileIndexes(), (i: number) => {
          Column() {
            LoadingProgress()
              .width(20)
              .height(20)
              .color($r('app.color.text_secondary'))
          }
          .width(62)
          .height(62)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .borderRadius(5)
          .backgroundColor($r('app.color.bg_card'))
        }, (i: number) => `uploading_tile_${i}`)

        if (this.uploadingVideo || this.replyVideoUrl.length > 0) {
          Stack({ alignContent: Alignment.TopEnd }) {
            Column({ space: 4 }) {
              if (this.uploadingVideo) {
                LoadingProgress()
                  .width(20)
                  .height(20)
                  .color(Color.White)
                Text('上传中')
                  .fontSize(10)
                  .fontColor('#CCFFFFFF')
              } else {
                SymbolGlyph($r('sys.symbol.video'))
                  .fontSize(24)
                  .fontColor([Color.White])
                Text('视频')
                  .fontSize(10)
                  .fontColor('#CCFFFFFF')
              }
            }
            .width(88)
            .height(62)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .borderRadius(5)
            .backgroundColor('#FF1D1F23')

            if (!this.uploadingVideo) {
              Row() {
                SymbolGlyph($r('sys.symbol.xmark'))
                  .fontSize(10)
                  .fontColor([Color.White])
              }
              .width(18)
              .height(18)
              .justifyContent(FlexAlign.Center)
              .borderRadius(9)
              .backgroundColor('#B3000000')
              .margin({ top: 3, right: 3 })
              .onClick(() => {
                this.replyVideoUrl = '';
              })
            }
          }
          .width(88)
          .height(62)
        }
      }
      .padding({ top: 8, bottom: 2 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
  }

  /** 官方 28 款黄脸/哈士奇表情面板（内嵌在工具栏下方，本地资源秒显） */
  @Builder
  EmojiPanel() {
    Column() {
      Grid() {
        ForEach(HUPU_EMOJIS, (em: HupuEmojiItem) => {
          GridItem() {
            Column() {
              Image($rawfile(em.rawfile))
                .width(35)
                .height(35)
                .objectFit(ImageFit.Contain)
            }
            .width('100%')
            .height(50)
            .justifyContent(FlexAlign.Center)
            .alignItems(HorizontalAlign.Center)
            .onClick(() => {
              this.insertEmoji(em);
            })
          }
        }, (em: HupuEmojiItem) => em.code)
      }
      .width('100%')
      .height(244)
      .columnsTemplate('1fr 1fr 1fr 1fr 1fr 1fr 1fr')
      .rowsGap(2)
      .columnsGap(2)
      .padding({ left: 10, right: 10, top: 4 })
      .scrollBar(BarState.Off)

      Text('点击表情插入到光标处 · 点击「发布」发送')
        .fontSize(10)
        .fontColor($r('app.color.text_tertiary'))
        .width('100%')
        .textAlign(TextAlign.Center)
        .padding({ top: 4, bottom: 4 })
    }
    .width('100%')
    .backgroundColor($r('app.color.bg_card'))
  }

  /**
   * 官方风格回复面板（对齐参考稿）：
   * 顶部「发布回复」+ 右上角放大/缩小按钮与关闭 → 灰色内底多行输入框（键盘回车为「换行」）→
   * 工具栏（图片 / 视频 / 表情 + 右侧红色「发布」矩形按钮）；底部贴键盘上沿。
   * 点放大按钮后输入框撑满键盘上方整块可用区域。
   */
  @Builder
  ReplyComposer() {
    Column() {
      // 1. 标题栏
      Row() {
        Text('发布回复')
          .fontSize(14)
          .fontColor($r('app.color.text_secondary'))
        if (this.replyTargetPid.length > 0) {
          Row({ space: 4 }) {
            Text(`回复 @${this.replyTargetUser}`)
              .fontSize(11)
              .fontColor($r('app.color.brand_primary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .constraintSize({ maxWidth: 150 })
            Text('×')
              .fontSize(12)
              .fontColor($r('app.color.text_tertiary'))
          }
          .padding({ left: 8, right: 6, top: 3, bottom: 3 })
          .backgroundColor($r('app.color.tag_bg'))
          .borderRadius(10)
          .margin({ left: 8 })
          .onClick(() => {
            this.replyTargetPid = '';
            this.replyTargetUser = '';
          })
        }

        Blank()

        Row() {
          SymbolGlyph(this.editorExpanded
            ? $r('sys.symbol.arrow_down_right_and_arrow_up_left')
            : $r('sys.symbol.arrow_up_left_and_arrow_down_right'))
            .fontSize(20)
            .fontColor([$r('app.color.text_secondary')])
        }
        .width(36)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.editorExpanded = !this.editorExpanded;
        })

        Row() {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(18)
            .fontColor([$r('app.color.text_secondary')])
        }
        .width(32)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.closeCommentEditor();
        })
      }
      .width('100%')
      .height(44)
      .padding({ left: 16, right: 12 })
      .alignItems(VerticalAlign.Center)

      // 2. 灰色内底输入区（普通态高约 92vp，放大态撑满剩余空间）
      Column() {
        Column() {
          TextArea({
            text: this.inputText,
            placeholder: '说点什么...',
            controller: this.replyAreaController
          })
            .id('replyInput')
            .fontSize(15)
            .lineHeight(22)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_tertiary'))
            .placeholderFont({ size: 14 })
            .caretColor($r('app.color.brand_primary'))
            .enterKeyType(EnterKeyType.NEW_LINE)
            .backgroundColor(Color.Transparent)
            .borderRadius(0)
            .padding(0)
            .width('100%')
            .height(this.editorExpanded ? '100%' : 72)
            .onChange((v: string) => {
              this.inputText = v;
            })
            .onTextSelectionChange((start: number, end: number) => {
              this.selStart = start;
              this.selEnd = end;
            })
            .onFocus(() => {
              this.replyInputFocused = true;
              this.emojiPanelOpen = false;
            })
            .onBlur(() => {
              this.replyInputFocused = false;
            })
        }
        .width('100%')
        .layoutWeight(this.editorExpanded ? 1 : 0)
        .alignItems(HorizontalAlign.Start)

        if (this.replyImages.length > 0 || this.uploadingImgCount > 0 ||
          this.replyVideoUrl.length > 0 || this.uploadingVideo) {
          this.MediaPreviewStrip()
        }
      }
      .width('100%')
      .layoutWeight(this.editorExpanded ? 1 : 0)
      .padding({ left: 10, right: 10, top: 8, bottom: 8 })
      .margin({ left: 14, right: 14 })
      .borderRadius(6)
      .backgroundColor($r('app.color.tag_bg'))
      .alignItems(HorizontalAlign.Start)

      // 3. 工具栏：图片 / 视频 / 表情 + 发布
      Row() {
        Row({ space: 24 }) {
          Row() {
            SymbolGlyph($r('sys.symbol.picture'))
              .fontSize(23)
              .fontColor([$r('app.color.text_primary')])
          }
          .width(30)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .opacity(this.replyImages.length + this.uploadingImgCount >= 9 ? 0.4 : 1)
          .onClick(() => {
            this.pickAndUploadReplyImages();
          })

          Row() {
            SymbolGlyph($r('sys.symbol.video'))
              .fontSize(23)
              .fontColor([$r('app.color.text_primary')])
          }
          .width(30)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .opacity(this.uploadingVideo || this.replyVideoUrl.length > 0 ? 0.45 : 1)
          .onClick(() => {
            this.pickAndUploadReplyVideo();
          })

          Row() {
            SymbolGlyph(this.emojiPanelOpen
              ? $r('sys.symbol.face_smiling_fill')
              : $r('sys.symbol.face_smiling'))
              .fontSize(23)
              .fontColor([this.emojiPanelOpen ? $r('app.color.brand_primary') : $r('app.color.text_primary')])
          }
          .width(30)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.toggleEmojiPanel();
          })
        }
        .alignItems(VerticalAlign.Center)

        Blank()

        Row() {
          Text(this.sendingReply ? '发布中…' : '发布')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(Color.White)
        }
        .width(72)
        .height(32)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .borderRadius(3)
        .backgroundColor($r('app.color.brand_primary'))
        .opacity(this.canPublish() ? 1 : 0.65)
        .onClick(() => {
          this.sendReply();
        })
      }
      .width('100%')
      .height(50)
      .padding({ left: 14, right: 14 })
      .alignItems(VerticalAlign.Center)

      // 4. 表情宫格面板
      if (this.emojiPanelOpen) {
        this.EmojiPanel()
      }
    }
    .width('100%')
    .height(this.editorExpanded ? '100%' : 'auto')
    .backgroundColor($r('app.color.bg_card'))
    .borderRadius({ topLeft: 16, topRight: 16 })
    .padding({ bottom: this.sheetBottomPad() })
    .alignItems(HorizontalAlign.Start)
    .shadow({ radius: 16, color: '#3D000000', offsetX: 0, offsetY: -3 })
  }

  private capsuleBarHostHeight(): number {
    // 顶部留 14vp 给系统材质阴影与按压形变扩散，底部留 4vp 余量 + 导航避让区
    return 14 + CAPSULE_H + this.replyBarBottomPad() + 4;
  }

  /**
   * 底部双胶囊内容（作为横向 Tabs 的底部 TabBar 内容）。
   * 官方《沉浸光感常见问题》明确：systemMaterial(ImmersiveMaterial) 仅允许在
   * Navigation/NavDestination 标题栏 或 横向 Tabs 的底部 TabBar（BarPosition.End）内生效，
   * 放在普通 Stack/Row 内容区会被系统静默判定 out of scope 而不绘制材质滤镜层。
   */
  @Builder
  ReplyBar() {
    Row({ space: 15 }) {
      this.WriteCapsule()
      this.ActionCapsule()
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 14, bottom: this.replyBarBottomPad() + 4 })
    .alignItems(VerticalAlign.Center)
    .hitTestBehavior(HitTestMode.Transparent)
  }

  /**
   * 承载双胶囊的官方生效容器：横向 Tabs + barPosition=End 底部 TabBar（systemMaterial 生效范围）。
   * 外层 TabBar 自身完全透明、无模糊、无分隔线、barOverlap 叠在列表底部，
   * 让正文透过两枚胶囊之间与胶囊本身被系统原生材质模糊；非胶囊区域触摸穿透给下方列表。
   */
  @Builder
  CapsuleBarHost() {
    Tabs({ barPosition: BarPosition.End, index: 0 }) {
      TabContent() {
        Column()
          .width('100%')
          .height(1)
      }
      .tabBar(this.ReplyBar())
    }
    .vertical(false)
    .scrollable(false)
    .barMode(BarMode.Fixed)
    .barHeight('auto', true)
    .barOverlap(true)
    .barBackgroundColor(Color.Transparent)
    .barBackgroundBlurStyle(BlurStyle.NONE)
    .divider(null)
    .clip(false)
    .width('100%')
    .height(this.capsuleBarHostHeight())
    .hitTestBehavior(HitTestMode.Transparent)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.TopStart }) {
        // 主页面层
        Column() {
          AppNavBar({ title: '帖子详情' })
          if (this.state === LoadState.Ready) {
            Column() {
              Stack({ alignContent: Alignment.Bottom }) {
                List({ space: 0, scroller: this.listScroller }) {
                  ListItem() {
                    this.HeaderCard()
                  }
                  .margin({ bottom: Spacing.sm })

                  ListItem() {
                    this.MainSortHeaderBar()
                  }

                  ForEach(this.mainFeedRows, (row: MainFeedRow) => {
                    ListItem() {
                      MainListRowView({
                        row: row,
                        mainState: this.mainCommentState,
                        busyPid: this.lightingPid,
                        onOpenSheet: (it: ReplyItem) => {
                          this.openReplySheet(it);
                        },
                        onLight: (it: ReplyItem) => {
                          this.lightFloor(it);
                        },
                        onReply: (it: ReplyItem) => {
                          this.openCommentEditor(it.pid, it.userName);
                        },
                        onOpenUser: (puid: string) => {
                          this.openUserSpace(puid);
                        },
                        onOpenViewer: (urls: string[], idx: number) => {
                          this.openViewer(urls, idx);
                        },
                        onRetryMain: () => {
                          this.loadMainComments(true);
                        }
                      })
                    }
                  }, (row: MainFeedRow) => row.key)

                  // 末尾占位：最后一条回复可完整滚出悬浮胶囊栏之上
                  ListItem() {
                    Row()
                      .width('100%')
                      .height(this.listBottomInset())
                  }
                }
                .onScrollIndex((start: number, end: number, _center: number) => {
                  this.onMainScrollIndex(start, end);
                })
                .onReachEnd(() => {
                  this.onMainReachEnd();
                })
                .onTouch((e: TouchEvent) => {
                  // 用户手动触摸屏幕立即解除按钮跳转的滚动联动屏蔽
                  if (e.type === TouchType.Down) {
                    this.segMutedUntil = 0;
                  }
                })
                .cachedCount(4)
                .width('100%')
                .height('100%')
                .backgroundColor($r('app.color.bg_page'))
                .scrollBar(BarState.Off)

                // 吸顶排序栏（覆盖在列表顶部，位于 AppNavBar 下方）
                if (this.showStickySort) {
                  Column() {
                    this.MainSortHeaderBar()
                  }
                  .width('100%')
                  .height('100%')
                  .justifyContent(FlexAlign.Start)
                  .hitTestBehavior(HitTestMode.Transparent)
                }

                // 常态悬浮双胶囊（置于官方横向 Tabs 底部 TabBar 生效容器内；写评论/二级弹窗打开时隐藏）
                if (!this.commentEditorOpen && this.replySheets.length === 0) {
                  this.CapsuleBarHost()
                }
              }
              .width('100%')
              .height('100%')
            }
            .width('100%')
            .layoutWeight(1)
          } else if (this.state === LoadState.Loading) {
            Scroll() {
              DetailSkeleton()
            }
            .width('100%')
            .layoutWeight(1)
            .padding({ left: Spacing.lg, right: Spacing.lg, top: Spacing.lg })
            .scrollBar(BarState.Off)
            .backgroundColor($r('app.color.bg_page'))
          } else {
            StateView({
              state: this.state,
              onRetry: () => {
                this.loadDetail();
                this.loadMainComments(true);
              }
            })
              .width('100%')
              .layoutWeight(1)
              .backgroundColor($r('app.color.bg_page'))
          }
        }
        .width('100%')
        .height('100%')

        // 二级弹窗栈（查看回复 → 再查看回复 → ……，按栈顺序依次叠放；每层 @ObjectLink 独立实时刷新）
        if (this.replySheets.length > 0) {
          ForEach(this.replySheets, (lvl: ReplySheetLevel) => {
            ReplySheetView({
              lvl: lvl,
              bottomPadVp: this.replyBarBottomPad(),
              busyPid: this.lightingPid,
              onCloseOne: () => {
                this.closeTopReplySheet();
              },
              onCloseAll: () => {
                this.closeAllReplySheets();
              },
              onLoadMore: (key: string, reset: boolean) => {
                this.loadSheetLevel(key, reset);
              },
              onSortChange: (key: string, mode: number) => {
                this.selectSheetSort(key, mode);
              },
              onOpenSheet: (it: ReplyItem) => {
                this.openReplySheet(it);
              },
              onLight: (it: ReplyItem) => {
                this.lightFloor(it);
              },
              onReply: (it: ReplyItem) => {
                this.openCommentEditor(it.pid, it.userName);
              },
              onOpenUser: (puid: string) => {
                this.openUserSpace(puid);
              },
              onOpenViewer: (urls: string[], idx: number) => {
                this.openViewer(urls, idx);
              }
            })
          }, (lvl: ReplySheetLevel) => lvl.key)
        }

        // 回复输入面板（置于二级弹窗之上，键盘弹起时可在弹窗内直接回复）
        if (this.commentEditorOpen) {
          Stack({ alignContent: Alignment.Bottom }) {
            Column()
              .width('100%')
              .height('100%')
              .backgroundColor('#4D000000')
              .onClick(() => {
                this.closeCommentEditor();
              })
            this.ReplyComposer()
          }
          .width('100%')
          .height('100%')
        }
      }
      .width('100%')
      .height('100%')
    }
    .hideTitleBar(true)
    .onBackPressed(() => {
      // 返回优先级：回复输入面板 → 最顶上一层二级弹窗 → 退出帖子页
      if (this.commentEditorOpen) {
        this.closeCommentEditor();
        return true;
      }
      if (this.replySheets.length > 0) {
        this.closeTopReplySheet();
        return true;
      }
      return false;
    })
    .onHidden(() => {
      // 离开页面（进入子页/切后台）：恢复全局默认 OFFSET 键盘避让，避免影响其它子页；暂停视频避免后台偷跑流量
      this.setKbResize(false);
      if (this.detail.hasVideo && this.detail.videoUrl.length > 0) {
        this.resumeOnShow = this.videoPlaying;
        this.videoController.pause();
      }
    })
    .onShown(() => {
      // 回到本页恢复 RESIZE 键盘避让；续播视频（手动起播的也算，与自动播放开关无关）
      this.setKbResize(true);
      if (this.resumeOnShow) {
        this.resumeOnShow = false;
        this.videoController.start();
      }
    })
    .backgroundColor($r('app.color.bg_page'))
  }
}
