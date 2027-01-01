import { NbaApi } from '../network/NbaApi';
import {
  PlayerHeadInfo,
  PlayerSeasonData,
  PlayerStageStats,
  PlayerStatSection,
  PlayerStatItem,
  ShootZone,
  ShootHotMapData,
  AwardItem
} from '../model/Models';
import { LoadState, StateView } from '../views/StateView';
import { Spacing, Radius, RouteName } from '../common/Theme';
import { ImageKnifeComponent } from '@ohos/imageknife';
import { AppNavBar } from '../views/AppNavBar';

/** 官方热图画布为 750×616、篮筐在顶部；14 个数组槽位对应 [x, y, 字号]（与官方 H5 一致） */
const HOT_LABEL_POS: number[][] = [
  [380, 170, 24],
  [200, 90, 24],
  [380, 250, 24],
  [560, 90, 24],
  [650, 90, 24],
  [555, 300, 24],
  [375, 340, 24],
  [200, 300, 24],
  [100, 90, 24],
  [35, 50, 18],
  [135, 500, 24],
  [375, 575, 24],
  [660, 500, 24],
  [715, 50, 18]
];

class StageOption {
  key: string = '';
  label: string = '';
}

const STAGE_OPTIONS: StageOption[] = [
  { key: 'PRESEASON', label: '季前赛' },
  { key: 'REGULAR', label: '常规赛' },
  { key: 'PLAYOFF', label: '季后赛' }
];

/** 按阶段 key 取数据（避免基础/进阶阶段列表长度不一致导致下标错位） */
function stageItemsOf(stages: PlayerStageStats[], stageKey: string): PlayerStatItem[] {
  for (const s of stages) {
    if (s.stage === stageKey) {
      return s.items;
    }
  }
  return [];
}

/** 单项数据格：数值 + 名称 + 可选排名角标（@Prop 保证切阶段必刷新） */
@Component
struct StatCellView {
  @Prop item: PlayerStatItem = new PlayerStatItem();
  @Prop rankPrefix: string = '';
  @Consume('pageStack') pageStack: NavPathStack;

  build() {
    Column({ space: 4 }) {
      Text(this.item.quota.length > 0 ? this.item.quota : '-')
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .maxLines(1)
      Text(this.item.cnName)
        .fontSize(11)
        .fontColor($r('app.color.text_secondary'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if (this.item.rank > 0) {
        Row({ space: 2 }) {
          if (this.rankPrefix.length > 0) {
            Text(this.rankPrefix)
              .fontSize(9)
              .fontColor($r('app.color.text_tertiary'))
          }
          Text(`${this.item.rank}`)
            .fontSize(9)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.brand_primary'))
          Text('›')
            .fontSize(10)
            .fontColor($r('app.color.text_tertiary'))
        }
        .height(17)
        .padding({ left: 4, right: 4 })
        .backgroundColor($r('app.color.bg_page'))
        .borderRadius(3)
        .margin({ top: 2 })
        .onClick(() => {
          if (this.item.url.length > 0) {
            this.pageStack.pushPathByName(RouteName.LIVE_WEB, `${this.item.url}||${this.item.cnName}排行榜`);
          }
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ bottom: 14 })
  }
}

/** 数据区块卡片：区块标题 + 4 列无边线网格 + 可选虎扑篮球百科链接 */
@Component
struct StatSectionCard {
  @Prop title: string = '';
  @Prop items: PlayerStatItem[] = [];
  @Prop rankPrefix: string = '联盟第';
  @Prop stageKey: string = '';
  @Prop encyclTitle: string = '';
  @Prop encyclTid: string = '';
  @Consume('pageStack') pageStack: NavPathStack;

  private rows(): PlayerStatItem[][] {
    const rows: PlayerStatItem[][] = [];
    let cur: PlayerStatItem[] = [];
    for (const it of this.items) {
      cur.push(it);
      if (cur.length === 4) {
        rows.push(cur);
        cur = [];
      }
    }
    if (cur.length > 0) {
      rows.push(cur);
    }
    return rows;
  }

  build() {
    Column() {
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.text_primary'))
        .width('100%')
        .padding({ top: 14, bottom: 8 })

      Column() {
        if (this.items.length > 0) {
          ForEach(this.rows(), (row: PlayerStatItem[], rowIdx: number) => {
            Row() {
              ForEach(row, (item: PlayerStatItem, colIdx: number) => {
                StatCellView({ item: item, rankPrefix: this.rankPrefix })
                  .width('25%')
              }, (item: PlayerStatItem, colIdx: number) => `${this.stageKey}_${rowIdx}_${colIdx}_${item.name}`)
            }
            .width('100%')
            .justifyContent(FlexAlign.Start)
            .alignItems(VerticalAlign.Top)
          }, (row: PlayerStatItem[], rowIdx: number) => `${this.stageKey}_row_${rowIdx}_${row[0].name}`)
        } else {
          Text('暂无数据')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding({ top: 10, bottom: 24 })
        }
      }
      .width('100%')
      .padding({ top: 14, left: 2, right: 2, bottom: this.items.length > 0 ? 0 : 14 })
      .backgroundColor($r('app.color.bg_card'))
      .borderRadius(Radius.sm)

      if (this.encyclTitle.length > 0 && this.encyclTid.length > 0) {
        Row() {
          Text(`虎扑篮球百科：${this.encyclTitle}`)
            .fontSize(12)
            .fontColor($r('app.color.text_secondary'))
            .layoutWeight(1)
          Text('›')
            .fontSize(15)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .height(38)
        .padding({ left: 2, right: 2 })
        .onClick(() => {
          this.pageStack.pushPathByName(RouteName.POST_DETAIL, this.encyclTid);
        })
      }
    }
    .width('100%')
  }
}

/** 球员主页（资料头 + 数据/投篮/资料 页签） */
@Component
export struct PlayerProfilePage {
  /** 格式："playerId||leagueType(可选，默认 NBA)" */
  param: string = '';
  @Consume('pageStack') pageStack: NavPathStack;
  @State head: PlayerHeadInfo = new PlayerHeadInfo();
  @State season: PlayerSeasonData = new PlayerSeasonData();
  @State careerSections: PlayerStatSection[] = [];
  @State state: LoadState = LoadState.Loading;
  @State tabSel: number = 0;
  @State stageKey: string = 'REGULAR';
  @State @Watch('drawHotMap') hotZones: ShootZone[] = [];
  @State hotState: LoadState = LoadState.Loading;
  @State hotStage: string = 'REGULAR';
  @State hotStageList: string[] = ['REGULAR', 'PLAYOFF'];
  @State hotLastUpdate: string = '';
  @State hotSeason: string = '';
  @State awards: AwardItem[] = [];
  private playerId: string = '';
  private league: string = 'NBA';
  private hotSeq: number = 0;
  private hotCache: Map<string, ShootHotMapData> = new Map();
  private hotSettings: RenderingContextSettings = new RenderingContextSettings(true);
  private hotCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.hotSettings);
  private hotCanvasReady: boolean = false;

  aboutToAppear(): void {
    const parts: string[] = this.param.split('||');
    if (parts.length >= 1) {
      this.playerId = parts[0];
    }
    if (parts.length >= 2 && parts[1].length > 0) {
      this.league = parts[1];
    }
    this.load();
  }

  private async load(): Promise<void> {
    this.state = LoadState.Loading;
    try {
      this.head = await NbaApi.getPlayerHeadInfo(this.playerId, this.league);
    } catch (e) {
      try {
        const alt: string = this.league === 'NBA' ? 'CBA' : 'NBA';
        this.head = await NbaApi.getPlayerHeadInfo(this.playerId, alt);
        this.league = alt;
      } catch (e2) {
        this.state = LoadState.Error;
        return;
      }
    }
    const seasonP: Promise<PlayerSeasonData> = NbaApi.getPlayerSeasonStats(this.playerId, this.league)
      .catch((): PlayerSeasonData => new PlayerSeasonData());
    const careerP: Promise<PlayerStatSection[]> = NbaApi.getPlayerCareerStats(this.playerId, this.league)
      .catch((): PlayerStatSection[] => []);
    const season: PlayerSeasonData = await seasonP;
    const career: PlayerStatSection[] = await careerP;
    this.season = season;
    this.careerSections = career;
    let initStage: string = this.season.anchorStage;
    if (initStage !== 'PRESEASON' && initStage !== 'REGULAR' && initStage !== 'PLAYOFF') {
      initStage = 'REGULAR';
    }
    this.stageKey = initStage;
    this.hotCache.clear();
    this.hotSeq++;
    if (this.tabSel === 1) {
      this.loadHotMap(this.hotStage);
    }
    this.state = LoadState.Ready;
    this.loadAwards();
  }

  private async loadAwards(): Promise<void> {
    try {
      this.awards = await NbaApi.getPlayerAwards(this.playerId, this.league);
    } catch (e) {
      this.awards = [];
    }
  }

  private applyHotData(data: ShootHotMapData): void {
    this.hotZones = data.zones;
    this.hotLastUpdate = data.lastUpdate;
    if (data.season.length > 0) {
      this.hotSeason = data.season;
    }
    if (data.stageTypes.length > 0) {
      this.hotStageList = data.stageTypes;
    }
    this.hotState = data.zones.length > 0 ? LoadState.Ready : LoadState.Empty;
  }

  /** 加载投篮热图（按阶段缓存，切换立即恢复） */
  private async loadHotMap(stage: string): Promise<void> {
    const cached: ShootHotMapData | undefined = this.hotCache.get(stage);
    if (cached) {
      this.applyHotData(cached);
      return;
    }
    const seq: number = ++this.hotSeq;
    this.hotState = LoadState.Loading;
    try {
      const data: ShootHotMapData = await NbaApi.getShootHotMap(this.playerId, this.league, stage);
      this.hotCache.set(stage, data);
      if (seq !== this.hotSeq || stage !== this.hotStage) {
        return;
      }
      this.applyHotData(data);
    } catch (e) {
      if (seq === this.hotSeq && stage === this.hotStage) {
        this.hotState = LoadState.Error;
      }
    }
  }

  private posNumberText(): string {
    if (this.head.position.length > 0 && this.head.number.length > 0) {
      return `${this.head.position} / ${this.head.number}号`;
    }
    if (this.head.position.length > 0) {
      return this.head.position;
    }
    if (this.head.number.length > 0) {
      return `${this.head.number}号`;
    }
    return '';
  }

  private draftText(): string {
    if (this.head.draftYear.length === 0) {
      return '';
    }
    let s: string = `${this.head.draftYear}年`;
    if (this.head.draftRound > 0) {
      s = s + ` 第${this.head.draftRound}轮`;
    }
    if (this.head.draftPick > 0) {
      s = s + ` 第${this.head.draftPick}顺位`;
    }
    return s;
  }

  private salaryText(): string {
    if (this.head.salary <= 0) {
      return '';
    }
    return `${(this.head.salary / 10000).toFixed(0)}万美元/年`;
  }

  private hotStageLabel(stage: string): string {
    switch (stage) {
      case 'REGULAR': return '常规赛';
      case 'PLAYOFF': return '季后赛';
      case 'PRESEASON': return '季前赛';
      case 'ALLSTAR': return '全明星赛';
      default: return stage;
    }
  }

  /** 读取资源颜色为 #RRGGBB 字符串（供 Canvas 使用，自动适配深浅色） */
  private resColorHex(res: Resource, fallback: string): string {
    try {
      const v: number = getContext(this).resourceManager.getColorSync(res.id) >>> 0;
      return `#${('00000' + (v & 0xFFFFFF).toString(16)).slice(-6)}`;
    } catch (e) {
      return fallback;
    }
  }

  private hotFillColor(z: ShootZone, cHigh: string, cMid: string, cLow: string): string {
    if (z.level === 1) {
      return cHigh;
    }
    if (z.level === 2) {
      return cMid;
    }
    if (z.level === 3) {
      return cLow;
    }
    // 无数据区域：使用接口返回的浅灰底色（默认 #eeebeb）
    return z.color.length === 7 ? z.color : '#eeebeb';
  }

  /** 官方 750×616 画布下的 14 个区域填充路径（下标 0..13 对应 shootAreaDTOList 顺序） */
  private drawZoneShape(ctx: CanvasRenderingContext2D, idx: number): void {
    ctx.beginPath();
    switch (idx) {
      case 0:
        ctx.arc(375, 80, 129, 0, 2 * Math.PI, true);
        break;
      case 1:
        ctx.moveTo(265, 295);
        ctx.quadraticCurveTo(90, 175, 155, 0);
        ctx.lineTo(276, 0);
        ctx.quadraticCurveTo(203, 117, 315, 195);
        ctx.closePath();
        break;
      case 2:
        ctx.moveTo(485, 295);
        ctx.quadraticCurveTo(377, 340, 264, 295);
        ctx.lineTo(315, 195);
        ctx.quadraticCurveTo(367, 220, 435, 195);
        ctx.closePath();
        break;
      case 3:
        ctx.moveTo(594, 0);
        ctx.quadraticCurveTo(660, 180, 485, 295);
        ctx.lineTo(435, 195);
        ctx.quadraticCurveTo(545, 115, 472, 0);
        ctx.closePath();
        break;
      case 4:
        ctx.moveTo(690, 0);
        ctx.quadraticCurveTo(697, 200, 650, 251);
        ctx.lineTo(575, 208);
        ctx.quadraticCurveTo(630, 110, 594, 0);
        ctx.closePath();
        break;
      case 5:
        ctx.moveTo(645, 250);
        ctx.quadraticCurveTo(660, 290, 490, 400);
        ctx.lineTo(465, 300);
        ctx.quadraticCurveTo(540, 265, 575, 205);
        ctx.closePath();
        break;
      case 6:
        ctx.moveTo(500, 390);
        ctx.quadraticCurveTo(360, 430, 245, 390);
        ctx.lineTo(285, 300);
        ctx.quadraticCurveTo(375, 335, 460, 300);
        ctx.closePath();
        break;
      case 7:
        ctx.moveTo(250, 390);
        ctx.quadraticCurveTo(160, 360, 100, 255);
        ctx.lineTo(175, 205);
        ctx.quadraticCurveTo(215, 272, 285, 300);
        ctx.closePath();
        break;
      case 8:
        ctx.moveTo(100, 255);
        ctx.quadraticCurveTo(50, 145, 65, 0);
        ctx.lineTo(155, 0);
        ctx.quadraticCurveTo(120, 110, 175, 205);
        ctx.closePath();
        break;
      case 9:
        ctx.moveTo(0, 0);
        ctx.lineTo(65, 0);
        ctx.lineTo(65, 113);
        ctx.lineTo(0, 113);
        ctx.closePath();
        break;
      case 10:
        ctx.moveTo(210, 610);
        ctx.lineTo(0, 610);
        ctx.lineTo(0, 113);
        ctx.lineTo(65, 113);
        ctx.quadraticCurveTo(80, 320, 275, 400);
        ctx.closePath();
        break;
      case 11:
        ctx.moveTo(474, 400);
        ctx.lineTo(540, 610);
        ctx.lineTo(210, 610);
        ctx.lineTo(275, 400);
        ctx.quadraticCurveTo(375, 430, 475, 400);
        ctx.closePath();
        break;
      case 12:
        ctx.moveTo(750, 113);
        ctx.lineTo(750, 610);
        ctx.lineTo(540, 610);
        ctx.lineTo(474, 400);
        ctx.quadraticCurveTo(665, 325, 685, 113);
        ctx.closePath();
        break;
      case 13:
        ctx.moveTo(750, 0);
        ctx.lineTo(750, 113);
        ctx.lineTo(685, 113);
        ctx.lineTo(685, 0);
        ctx.closePath();
        break;
      default:
        break;
    }
  }

  private drawHotMap(): void {
    if (!this.hotCanvasReady) {
      return;
    }
    const ctx: CanvasRenderingContext2D = this.hotCtx;
    const cw: number = ctx.width;
    const ch: number = ctx.height;
    if (cw <= 0 || ch <= 0 || this.hotZones.length === 0) {
      return;
    }
    const cHigh: string = this.resColorHex($r('app.color.hot_high'), '#FF782D');
    const cMid: string = this.resColorHex($r('app.color.hot_mid'), '#FFD600');
    const cLow: string = this.resColorHex($r('app.color.hot_low'), '#46B6F5');
    const cText: string = this.resColorHex($r('app.color.hot_text'), '#EDEEF1');

    const sx: number = cw / 750;
    const sy: number = ch / 616;

    // 1. 色块在缩放矩阵下绘制（坐标为官方 750×616 逻辑值）
    ctx.save();
    ctx.scale(sx, sy);
    ctx.clearRect(0, 0, 750, 616);
    const count: number = Math.min(14, this.hotZones.length);
    for (let i = 0; i < count; i++) {
      const z: ShootZone = this.hotZones[i];
      this.drawZoneShape(ctx, i);
      ctx.fillStyle = this.hotFillColor(z, cHigh, cMid, cLow);
      ctx.fill();
    }
    ctx.restore();

    // 2. 文字恢复单位矩阵后绘制：避免 ctx.scale 与 px 物理像素换算双重缩小字号。
    //    Canvas 坐标单位为 vp，字号同样显式用 vp，比例与官方 24/750、18/750 一致。
    ctx.fillStyle = cText;
    ctx.textAlign = 'center';
    ctx.textBaseline = 'alphabetic';
    for (let i = 0; i < count; i++) {
      const z: ShootZone = this.hotZones[i];
      if (z.fgs <= 0) {
        continue;
      }
      const pos: number[] = HOT_LABEL_POS[i];
      const xVp: number = pos[0] * sx;
      const yVp: number = pos[1] * sy;
      const fsVp: number = pos[2] * sx;
      ctx.font = `bold ${fsVp.toFixed(2)}vp sans-serif`;
      ctx.fillText(z.fgp, xVp, yVp);
      ctx.fillText(`${z.fgm}/${z.fgs}`, xVp, yVp + 25 * sy);
    }
  }

  @Builder
  HeaderCard() {
    Column({ space: 12 }) {
      Row({ space: 14 }) {
        ImageKnifeComponent({
          imageKnifeOption: {
            loadSrc: this.head.photo,
            objectFit: ImageFit.Cover,
            border: { radius: 8 }
          }
        })
          .width(84)
          .height(84)

        Column({ space: 6 }) {
          Text(this.head.name.length > 0 ? this.head.name : this.head.alias)
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.head.engName.length > 0) {
            Text(this.head.engName)
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .maxLines(1)
          }
          Row({ space: 8 }) {
            if (this.head.teamName.length > 0) {
              Row({ space: 4 }) {
                ImageKnifeComponent({
                  imageKnifeOption: {
                    loadSrc: this.head.teamLogo,
                    objectFit: ImageFit.Contain
                  }
                })
                  .width(16)
                  .height(16)
                Text(this.head.teamName)
                  .fontSize(12)
                  .fontColor($r('app.color.text_secondary'))
              }
            }
            if (this.head.nick.length > 0) {
              Text(`昵称 ${this.head.nick}`)
                .fontSize(11)
                .fontColor($r('app.color.text_tertiary'))
            }
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row() {
        Text(this.posNumberText())
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.head.age.length > 0 ? `${this.head.age}岁` : '')
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.head.height.length > 0 ? `${this.head.height}m` : '')
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text(this.head.weight.length > 0 ? `${this.head.weight}kg` : '')
          .fontSize(13)
          .fontColor($r('app.color.text_primary'))
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding({ top: 8, bottom: 4 })
    }
    .width('100%')
    .padding(Spacing.lg)
    .backgroundColor($r('app.color.bg_card'))
  }

  @Builder
  TabItem(label: string, idx: number) {
    Column({ space: 5 }) {
      Text(label)
        .fontSize(15)
        .fontWeight(this.tabSel === idx ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(this.tabSel === idx ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
      Row()
        .width(40)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.tabSel === idx ? $r('app.color.brand_primary') : Color.Transparent)
    }
    .onClick(() => {
      this.tabSel = idx;
      if (idx === 1) {
        this.loadHotMap(this.hotStage);
      }
    })
  }

  @Builder
  TabBar() {
    Row({ space: 22 }) {
      this.TabItem('数据', 0)
      this.TabItem('投篮', 1)
      this.TabItem('资料', 2)
      Blank()
      if (this.season.season.length > 0) {
        Text(`${this.season.season} 赛季`)
          .fontSize(11)
          .fontColor($r('app.color.text_tertiary'))
      }
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, top: 10, bottom: 8 })
  }

  /* ---------------- 数据页签 ---------------- */

  @Builder
  CareerFootnote() {
    Text('·篮板从1950-51赛季开始统计；时间从1951-52赛季开始统计；\n' +
      '·后场篮板、前场篮板、盖帽、抢断从1973-74赛季开始统计；\n' +
      '·失误从1977-78赛季开始统计；三分从1979-80赛季开始统计。')
      .fontSize(11)
      .fontColor($r('app.color.text_tertiary'))
      .lineHeight(18)
      .width('100%')
      .padding({ left: 4, right: 4, top: 4 })
  }

  @Builder
  DataTab() {
    Column() {
      // 官方同款三段切换栏：季前赛 / 常规赛 / 季后赛
      Row() {
        ForEach(STAGE_OPTIONS, (opt: StageOption) => {
          Text(opt.label)
            .fontSize(14)
            .fontWeight(this.stageKey === opt.key ? FontWeight.Medium : FontWeight.Normal)
            .fontColor(this.stageKey === opt.key ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
            .height('100%')
            .backgroundColor(this.stageKey === opt.key ? $r('app.color.seg_active_bg') : Color.Transparent)
            .borderRadius(3)
            .onClick(() => {
              this.stageKey = opt.key;
            })
        }, (opt: StageOption) => `seg_${opt.key}_${this.stageKey === opt.key ? 1 : 0}`)
      }
      .width('100%')
      .height(34)
      .padding(2)
      .backgroundColor($r('app.color.seg_track_bg'))
      .borderRadius(4)

      // 基础数据 / 进阶数据（同页依次展示，随上方阶段切换）
      ForEach(this.season.sections, (sec: PlayerStatSection) => {
        StatSectionCard({
          title: sec.title,
          items: stageItemsOf(sec.stages, this.stageKey),
          rankPrefix: sec.rankPrefix,
          stageKey: this.stageKey,
          encyclTitle: sec.encyclTitle,
          encyclTid: sec.encyclTid
        })
      }, (sec: PlayerStatSection) => `sec_${sec.key}`)

      // 生涯最高 / 生涯总数（季前赛不计入生涯，按官方显示“暂无数据”）
      ForEach(this.careerSections, (sec: PlayerStatSection, idx: number) => {
        Column() {
          StatSectionCard({
            title: sec.title,
            items: stageItemsOf(sec.stages, this.stageKey),
            rankPrefix: sec.rankPrefix,
            stageKey: this.stageKey,
            encyclTitle: '',
            encyclTid: ''
          })
          if (idx === this.careerSections.length - 1 && this.league === 'NBA') {
            this.CareerFootnote()
          }
        }
        .width('100%')
      }, (sec: PlayerStatSection) => `career_${sec.key}`)

      if (this.season.sections.length === 0 && this.careerSections.length === 0) {
        Text('暂无赛季数据')
          .fontSize(12)
          .fontColor($r('app.color.text_tertiary'))
          .width('100%')
          .textAlign(TextAlign.Center)
          .padding({ top: 40, bottom: 40 })
      }
    }
    .width('100%')
    .padding({ left: Spacing.lg, right: Spacing.lg, bottom: Spacing.lg })
  }

  /* ---------------- 投篮页签 ---------------- */

  @Builder
  HotCourt() {
    Stack() {
      Canvas(this.hotCtx)
        .width('100%')
        .height('100%')
        .onReady(() => {
          this.hotCanvasReady = true;
          this.drawHotMap();
        })
      Image($r('app.media.shoot_court_overlay'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .aspectRatio(750 / 616)
  }

  @Builder
  HotLegend() {
    Column({ space: 8 }) {
      Row({ space: 20 }) {
        Row({ space: 6 }) {
          Column().width(12).height(12).backgroundColor($r('app.color.hot_high'))
          Text('高于平均水平').fontSize(12).fontColor($r('app.color.text_primary'))
        }
        Row({ space: 6 }) {
          Column().width(12).height(12).backgroundColor($r('app.color.hot_mid'))
          Text('处于平均水平').fontSize(12).fontColor($r('app.color.text_primary'))
        }
        Row({ space: 6 }) {
          Column().width(12).height(12).backgroundColor($r('app.color.hot_low'))
          Text('低于平均水平').fontSize(12).fontColor($r('app.color.text_primary'))
        }
      }
      .width('100%')

      Text('三个数据分别是：该区域的命中率、命中数和出手数')
        .fontSize(12)
        .fontColor($r('app.color.text_secondary'))
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  HotTab() {
    Column({ space: 12 }) {
      // 阶段选择行：常规赛 / 季后赛（官方分段方块样式）
      Row({ space: 10 }) {
        if (this.hotSeason.length > 0) {
          Text(this.hotSeason)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
            .padding({ left: 12, right: 12, top: 7, bottom: 7 })
            .backgroundColor($r('app.color.tag_bg'))
            .borderRadius(4)
        }
        Row() {
          ForEach(this.hotStageList, (st: string) => {
            Text(this.hotStageLabel(st))
              .fontSize(14)
              .fontWeight(this.hotStage === st ? FontWeight.Medium : FontWeight.Normal)
              .fontColor(this.hotStage === st ? $r('app.color.text_primary') : $r('app.color.text_secondary'))
              .textAlign(TextAlign.Center)
              .padding({ left: 18, right: 18, top: 6, bottom: 6 })
              .backgroundColor(this.hotStage === st ? $r('app.color.seg_active_bg') : Color.Transparent)
              .borderRadius(3)
              .onClick(() => {
                if (this.hotStage !== st) {
                  this.hotStage = st;
                  this.loadHotMap(st);
                }
              })
          }, (st: string) => `hot_st_${st}_${this.hotStage === st ? 1 : 0}`)
        }
        .padding(2)
        .backgroundColor($r('app.color.seg_track_bg'))
        .borderRadius(4)

        Blank()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      // 标题与更新时间
      Row() {
        Text('投篮热图')
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.text_primary'))
        Blank()
        if (this.hotLastUpdate.length > 0 && this.hotState === LoadState.Ready) {
          Text(`更新于 ${this.hotLastUpdate}`)
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
        }
      }
      .width('100%')

      if (this.hotState === LoadState.Ready) {
        this.HotCourt()
        this.HotLegend()
      } else if (this.hotState === LoadState.Loading) {
        Column() {
          LoadingProgress()
            .width(32)
            .height(32)
            .color($r('app.color.text_tertiary'))
        }
        .width('100%')
        .aspectRatio(750 / 616)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
      } else {
        Column() {
          Text(this.hotState === LoadState.Empty ? '该阶段暂无投篮数据' : '投篮数据加载失败，点击重试')
            .fontSize(12)
            .fontColor($r('app.color.text_tertiary'))
        }
        .width('100%')
        .aspectRatio(750 / 616)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .onClick(() => {
          this.hotCache.delete(this.hotStage);
          this.loadHotMap(this.hotStage);
        })
      }
    }
    .width('100%')
    .padding(Spacing.lg)
  }

  /* ---------------- 资料页签 ---------------- */

  @Builder
  InfoRow(label: string, value: string) {
    Row() {
      Text(label)
        .fontSize(13)
        .fontColor($r('app.color.text_secondary'))
        .width(76)
      Text(value.length > 0 ? value : '—')
        .fontSize(13)
        .fontColor($r('app.color.text_primary'))
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 11, bottom: 11 })
  }

  @Builder
  AwardRow(item: AwardItem) {
    Row({ space: 10 }) {
      Text('🏆')
        .fontSize(15)
      Column({ space: 3 }) {
        Row({ space: 6 }) {
          Text(item.name)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))
          if (item.count > 1) {
            Text(`x${item.count}`)
              .fontSize(11)
              .fontColor($r('app.color.brand_primary'))
          }
        }
        if (item.dates.length > 0) {
          Text(item.dates.slice(0, 3).join(' · ') + (item.dates.length > 3 ? ' 等' : ''))
            .fontSize(11)
            .fontColor($r('app.color.text_tertiary'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  ProfileTab() {
    Column({ space: 10 }) {
      Column() {
        this.InfoRow('国籍', this.head.country)
        Divider().color($r('app.color.divider'))
        this.InfoRow('出生日期', this.head.birthDate)
        Divider().color($r('app.color.divider'))
        this.InfoRow('大学', this.head.college)
        Divider().color($r('app.color.divider'))
        this.InfoRow('选秀', this.draftText())
        Divider().color($r('app.color.divider'))
        this.InfoRow('薪资', this.salaryText())
        if (this.head.contract.length > 0) {
          Divider().color($r('app.color.divider'))
          this.InfoRow('合同', this.head.contract)
        }
      }
      .width('100%')
      .padding({ left: Spacing.lg, right: Spacing.lg })
      .backgroundColor($r('app.color.bg_card'))
      .borderRadius(Radius.md)

      if (this.awards.length > 0) {
        Column() {
          Row() {
            Text('荣誉')
              .fontSize(13)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.text_secondary'))
            Blank()
            Text(`共 ${this.awards.length} 项`)
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
          }
          .width('100%')
          .padding({ top: 12, bottom: 4 })

          ForEach(this.awards, (a: AwardItem) => {
            Column() {
              this.AwardRow(a)
              Divider().color($r('app.color.divider'))
            }
          }, (a: AwardItem) => `award_${a.name}`)
        }
        .width('100%')
        .padding({ left: Spacing.lg, right: Spacing.lg, bottom: 6 })
        .backgroundColor($r('app.color.bg_card'))
        .borderRadius(Radius.md)
      }
    }
    .width('100%')
    .padding(Spacing.lg)
  }

  build() {
    NavDestination() {
      Column() {
        AppNavBar({ title: this.head.name.length > 0 ? this.head.name : '球员资料' })
        if (this.state === LoadState.Ready) {
        Scroll() {
          Column({ space: 0 }) {
            this.HeaderCard()
            this.TabBar()
            if (this.tabSel === 0) {
              this.DataTab()
            } else if (this.tabSel === 1) {
              this.HotTab()
            } else {
              this.ProfileTab()
            }
            Text('数据来自虎扑')
              .fontSize(11)
              .fontColor($r('app.color.text_tertiary'))
              .width('100%')
              .textAlign(TextAlign.Center)
              .padding({ top: 12, bottom: 24 })
          }
          .width('100%')
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
        .backgroundColor($r('app.color.bg_page'))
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
          message: '暂无该球员资料',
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
    .backgroundColor($r('app.color.bg_page'))
  }
}
