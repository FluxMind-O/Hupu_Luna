/**
 * 虎扑数据结构模型（与 m.hupu.com 接口字段映射）
 */

/** 步行街/分区帖子流条目（/api/v2/bbs/walkingStreet/threads、/api/v2/bbs/topicThreads） */
export class ThreadListItem {
  tid: string = '';
  title: string = '';
  userName: string = '';
  userHeader: string = '';
  time: string = '';
  /** 多图列表（官方样式图网格用） */
  picUrls: string[] = [];
  replies: number = 0;
  recommendCount: number = 0;
  topicName: string = '';
  /** 所属话题 id（官方号发帖列表按此过滤到目标频道） */
  topicId: number = 0;
  /** 板块 fid（搜索结果按此过滤到目标频道） */
  fid: number = 0;
  topicIcon: string = '';
  coverUrl: string = '';
  isVideo: boolean = false;
  videoDuration: string = '';
  /** 视频直连播放地址（videoThread 时由 video.url 提供，带时效 auth_key） */
  videoUrl: string = '';
  /** 封面宽高（按真实比例渲染单图/视频区） */
  coverWidth: number = 0;
  coverHeight: number = 0;
  /** 分享数 */
  shareNum: number = 0;
  /** 浏览数（官方号发文列表提供） */
  visits: number = 0;
  /** 视频播放量（视频帖的"浏览"口径） */
  playNum: number = 0;
  /** 神回复（亮评）：内容 / 作者 / 亮数 */
  lightReplyContent: string = '';
  lightReplyUser: string = '';
  lightReplyCount: number = 0;
}

/** 帖子流响应包 */
export class ThreadListPage {
  items: ThreadListItem[] = [];
  hasMore: boolean = false;
  cursor: string = '';
}

/** 帖子详情 */
export class ThreadDetail {
  tid: string = '';
  /** 板块 fid（写接口需要） */
  fid: string = '';
  title: string = '';
  /** 正文（HTML 或内嵌 JSON 字符串） */
  content: string = '';
  contentImages: string[] = [];
  authorName: string = '';
  authorHeader: string = '';
  /** 楼主 puid（点击头像进楼主主页） */
  authorPuid: string = '';
  forumName: string = '';
  hits: number = 0;
  replies: number = 0;
  lights: number = 0;
  /** 分享数（m 站详情接口提供，PC 站详情缺省时由底栏单独补齐） */
  shareCount: number = 0;
  /** 收藏数（接口未直接提供，默认 0，收藏操作时本地叠加） */
  favCount: number = 0;
  /** 是否视频帖（仅 PC 站详情页提供；m 站 API 无此字段） */
  hasVideo: boolean = false;
  /** 视频直连播放地址（PC 站 video 字段，带时效 auth_key） */
  videoUrl: string = '';
  /** 视频封面 */
  videoCover: string = '';
  /** 视频原始宽高（按比例渲染用） */
  videoWidth: number = 0;
  videoHeight: number = 0;
}

/** 回复富文本分段：kind 0=文字 / 1=内联表情（小图） */
export class ReplyTextSeg {
  kind: number = 0;
  text: string = '';
  url: string = '';
  /** 本地内置官方表情 rawfile 路径（非空时优先本地渲染，零网络秒显） */
  rawfile: string = '';
  /** 内联表情显示尺寸（vp） */
  iconSize: number = 24;
}

/** 回复（楼层） */
export class ReplyItem {
  pid: string = '';
  /** 回复作者 puid（点亮需要） */
  puid: string = '';
  userName: string = '';
  userHeader: string = '';
  content: string = '';
  /** 富文本分段（文字 + 内联官方表情，按原文位置穿插） */
  richSegs: ReplyTextSeg[] = [];
  /** 父回复引用（本回复回复了另一条回复时展示灰色引用框） */
  quoteUserName: string = '';
  quoteContent: string = '';
  quotePid: string = '';
  /** 本次会话内本地已点亮标记（防重复点击） */
  litLocal: boolean = false;
  /** 普通大图（排除内联表情包后的大图列表，排在文字下方展示） */
  contentImages: string[] = [];
  /** 楼层视频地址（PC 回复 video 字段） */
  video: string = '';
  /** 楼层视频封面 */
  videoCover: string = '';
  light: number = 0;
  replyCount: number = 0;
  createDt: string = '';
  location: string = '';
  isLz: boolean = false;
}

/** 回复页响应包 */
export class ReplyListPage {
  items: ReplyItem[] = [];
  totalCount: number = 0;
  hasMore: boolean = false;
}

/** 社区分区下的板块 */
export class ZoneTopic {
  topicId: number = 0;
  topicName: string = '';
  topicLogo: string = '';
  count: string = '';
}

/** 社区分区分类（热门/步行街/体育...） */
export class ZoneCategory {
  categoryId: number = 0;
  name: string = '';
  topics: ZoneTopic[] = [];
}

/** 搜索结果条目 */
export class SearchItem {
  tid: string = '';
  title: string = '';
  summary: string = '';
  userName: string = '';
  forumName: string = '';
  replies: number = 0;
  createTime: number = 0;
  coverUrl: string = '';
}

/** 搜索响应包 */
export class SearchResultPage {
  items: SearchItem[] = [];
  hasMore: boolean = false;
}

/** NBA 新闻条目 */
export class NbaNewsItem {
  nid: string = '';
  tid: string = '';
  title: string = '';
  img: string = '';
  lights: number = 0;
  replies: number = 0;
  publishTime: string = '';
}

/** 榜单/排行通用行（球队与球员榜共用 UI 字段） */
export class RankRow {
  rank: number = 0;
  id: string = '';
  name: string = '';
  /** 头像/队标 */
  logo: string = '';
  /** 右侧主数值（如 36.5 / 118.8） */
  value: string = '';
  /** 次级信息（球队名 / 场均分板助等） */
  sub: string = '';
  /** 附加文本（战绩 / 胜率 / 近况等） */
  extra: string = '';
  /** 榜单点击目标：球队或球员 */
  isPlayer: boolean = false;
  /** 右侧展示的多个列（球队战绩用：胜-负 / 胜率 / 近况） */
  col1: string = '';
  col2: string = '';
  col3: string = '';
}

/** 榜单分组（球队榜的东部/西部/分区等） */
export class RankSection {
  key: string = '';
  title: string = '';
  /** 是否为球队战绩表格（多列），否则为单值统计 */
  isStanding: boolean = false;
  rows: RankRow[] = [];
}

/** 榜单分类项（左侧导航） */
export class RankCategory {
  key: string = '';
  name: string = '';
  /** 是否需要拉取接口（false 表示本地已带数据的分组） */
  remote: boolean = false;
}

/** 比赛条目 */
export class MatchItem {
  matchId: string = '';
  status: string = '';
  statusCn: string = '';
  statusDesc: string = '';
  homeName: string = '';
  awayName: string = '';
  homeTeamId: string = '';
  awayTeamId: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  matchTime: string = '';
  stage: string = '';
  /** 评分人数文案（如 "49.8万评分" / "4679评分"） */
  scorePv: string = '';
}

/** 投篮热图区域（shootHotMap） */
export class ShootZone {
  areaId: number = 0;
  fgs: number = 0;
  fgm: number = 0;
  fgp: string = '';
  level: number = 0;
  color: string = '';
}

/** 投篮热图返回（含更新时间、赛季与可选阶段列表） */
export class ShootHotMapData {
  zones: ShootZone[] = [];
  lastUpdate: string = '';
  season: string = '';
  stageTypes: string[] = [];
}

/** 荣誉明细 */
export class AwardDetail {
  season: string = '';
  awardDate: string = '';
}

/** 球员荣誉（playerAwardList） */
export class AwardItem {
  name: string = '';
  count: number = 0;
  dates: string[] = [];
}

/** 球员头部信息（playerPageHeadInfo） */
export class PlayerHeadInfo {
  playerId: string = '';
  name: string = '';
  alias: string = '';
  engName: string = '';
  nick: string = '';
  number: string = '';
  position: string = '';
  age: string = '';
  height: string = '';
  weight: string = '';
  country: string = '';
  college: string = '';
  draftYear: string = '';
  draftRound: number = 0;
  draftPick: number = 0;
  salary: number = 0;
  contract: string = '';
  teamName: string = '';
  teamLogo: string = '';
  photo: string = '';
  birthDate: string = '';
}

/** 球员单项数据 */
export class PlayerStatItem {
  name: string = '';
  cnName: string = '';
  quota: string = '';
  rank: number = 0;
  url: string = '';
  leagueAvg: string = '';
  leagueMax: string = '';
}

/** 某阶段（季前/常规/季后）的数据分组 */
export class PlayerStageStats {
  stage: string = '';
  label: string = '';
  items: PlayerStatItem[] = [];
}

/** 球员数据区块（基础数据/进阶数据/生涯最高/生涯总数等，按阶段索引数据） */
export class PlayerStatSection {
  key: string = '';
  title: string = '';
  /** 排名前缀：赛季维度“联盟第”，生涯总数“历史第”，生涯最高无排名 */
  rankPrefix: string = '联盟第';
  stages: PlayerStageStats[] = [];
  encyclTitle: string = '';
  encyclTid: string = '';
}

/** 球员赛季数据（playerSeasonStats） */
export class PlayerSeasonData {
  season: string = '';
  anchorStage: string = '';
  sections: PlayerStatSection[] = [];
}

/** 球员评分行（teamMatchRosterScoreStats） */
export class PlayerScoreRow {
  playerId: string = '';
  teamId: string = '';
  name: string = '';
  alias: string = '';
  number: string = '';
  position: string = '';
  photo: string = '';
  mins: string = '';
  pts: number = 0;
  reb: number = 0;
  ast: number = 0;
  stl: number = 0;
  blk: number = 0;
  fgp: string = '';
  starter: boolean = false;
  scoreAvg: number = 0;
  scoreCount: number = 0;
  /** 评分分布（roster 接口直接返回 {"2":n,"4":n,...}），SSR 空化时补齐详情页用 */
  scoreDistribution: ScoreBucket[] = [];
  comment: string = '';
  /** 亮评作者/时间/地点/点亮数（rosterScoreStats.comment 扩展字段，缺失为空） */
  commentUser: string = '';
  commentStar: number = 0;
  commentTime: string = '';
  commentLocation: string = '';
  commentLights: number = 0;
}

/** 比赛日（赛程分组） */
export class MatchDay {
  day: string = '';
  dayLabel: string = '';
  matches: MatchItem[] = [];
}

/** 评分分布分档（2/4/6/8/10 分档） */
export class ScoreBucket {
  score: number = 0;
  count: number = 0;
}

/** 球员评分详情 */
export class PlayerScoreDetail {
  playerName: string = '';
  alias: string = '';
  number: string = '';
  position: string = '';
  photo: string = '';
  mins: string = '';
  pts: number = 0;
  reb: number = 0;
  asts: number = 0;
  stl: number = 0;
  blk: number = 0;
  twoPoints: string = '';
  threePoints: string = '';
  ft: string = '';
  fgp: string = '';
  tpp: string = '';
  plusMinus: string = '';
  scoreAvg: number = 0;
  scoreCount: number = 0;
  buckets: ScoreBucket[] = [];
  /** 降级亮回复（仅旧接口无数据时使用） */
  comments: PlayerScoreComment[] = [];
  /** 新评分体系（basketball_item）主体编号，非空表示已接入官方完整分布与评论流 */
  subjectNo: string = '';
  hasSubject: boolean = false;
  /** 球队主题色（#RRGGBB）与 logo */
  bgColor: string = '';
  teamLogo: string = '';
  /** 数据摘要（如 32分4板5助…） */
  desc: string = '';
  /** 顶部比赛信息 */
  homeTeamName: string = '';
  awayTeamName: string = '';
  homeScore: string = '';
  awayScore: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  matchDateText: string = '';
}

/** 比赛下某个球员的官方评分主体（basketball_item 节点摘要） */
export class PlayerScoreSubject {
  playerId: string = '';
  itemNo: string = '';
  scoreAvg: number = 0;
  scorePersonCount: number = 0;
  buckets: ScoreBucket[] = [];
  bgColor: string = '';
  teamLogo: string = '';
  photo: string = '';
  name: string = '';
  mins: string = '';
  pts: string = '';
  reb: string = '';
  asts: string = '';
  stl: string = '';
  blk: string = '';
  plusMinus: string = '';
  desc: string = '';
  homeTeamName: string = '';
  awayTeamName: string = '';
  homeScore: string = '';
  awayScore: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  matchDateText: string = '';
}

/** 球员评分评论（含星级、头像、点亮数、属地、楼中楼） */
export class PlayerScoreComment {
  commentId: string = '';
  userId: string = '';
  userName: string = '';
  avatar: string = '';
  /** 评论者给球员打的分（2~10，映射 1~5 星），无分为 0 */
  score: number = 0;
  content: string = '';
  timeText: string = '';
  location: string = '';
  lightCount: number = 0;
  publishTimeMs: number = 0;
  /** 楼中楼引用（parentCommentCanSee 时展示） */
  replyToUser: string = '';
  replyToContent: string = '';
  /** 评论附图 URL */
  images: string[] = [];
  /** 内嵌楼中楼回复 */
  subComments: PlayerScoreComment[] = [];
  subCommentCount: number = 0;
  subHasMore: boolean = false;
  /** 楼中楼是否正在加载（UI 状态） */
  subLoading: boolean = false;
}

/** 球员评分评论分页 */
export class PlayerCommentPage {
  list: PlayerScoreComment[] = [];
  /** 下一页游标（publishTime，空 = 没有更多） */
  cursor: string = '';
  hasMore: boolean = false;
  /** 评论总数（全部回复页签显示） */
  commentCount: number = 0;
}

/** 直播平台入口（虎扑 matchTvList，如咪咕视频，pay=false 即免费） */
export class LiveTvEntry {
  name: string = '';
  url: string = '';
  pay: boolean = false;
}

/** 官方视频直播流（虎扑 matchVideoList），url 为可直接播放的 m3u8/mp4 */
export class LiveVideoEntry {
  title: string = '';
  url: string = '';
  cover: string = '';
  /** 清晰度标签（如 高清 / 蓝光），来源缺省时为空 */
  quality: string = '';
}

/** 比赛直播信息（m.hupu.com/{league}/live/{matchId} SSR 内嵌 matchInfo 摘要） */
export class MatchLiveInfo {
  /** 比赛状态：NOTSTARTED / INPROGRESS / COMPLETED */
  matchStatus: string = '';
  /** 状态文案（未开始 / 进行中 / 已结束） */
  statusText: string = '';
  /** 开始时间文案（如 11月02日 10:00） */
  startText: string = '';
  /** 虎扑自己的视频直播（App 专用链路）是否开放 */
  openLive: boolean = false;
  /** 官方直播平台入口（免费/付费） */
  tvList: LiveTvEntry[] = [];
  /** 官方视频流（可直接在 App 内播放） */
  videoList: LiveVideoEntry[] = [];
}

/** 战报事件（进球/红牌/关键镜头等） */
export class BattleEvent {
  time: string = '';
  title: string = '';
  gif: string = '';
  isKey: boolean = false;
}

/** 战报球队数据对比项 */
export class BattleStat {
  name: string = '';
  homeVal: string = '';
  awayVal: string = '';
}

/** 比赛战报（battleReport 接口） */
export class BattleReport {
  content: string = '';
  img: string = '';
  events: BattleEvent[] = [];
  stats: BattleStat[] = [];
  lineup: string = '';
}

/** 足球比赛条目（m.hupu.com/soccer/schedule） */
export class SoccerMatchItem {
  matchId: string = '';
  title: string = '';
  homeName: string = '';
  awayName: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  statusTxt: string = '';
  statusId: number = 0;
  timeText: string = '';
  pv: string = '';
  beginTime: number = 0;
}

/** 热榜条目（m.hupu.com/hot） */
export class HotRankItem {
  rank: number = 0;
  tagId: number = 0;
  tagName: string = '';
  heat: number = 0;
  competitionType: string = '';
  updateDesc: string = '';
}

/** 楼中楼回复（评论的回复） */
export class SubReplyItem {
  parentPid: string = '';
  pid: string = '';
  /** 作者 puid（点击头像进主页用） */
  puid: string = '';
  userName: string = '';
  userHeader: string = '';
  content: string = '';
  richSegs: ReplyTextSeg[] = [];
  contentImages: string[] = [];
  video: string = '';
  videoCover: string = '';
  light: number = 0;
  createDt: string = '';
  isLz: boolean = false;
}

/** 专区信息（PC 话题页头部解析） */
export class TopicInfo {
  topicId: number = 0;
  /** 专区名（如 NBA2KOL2） */
  name: string = '';
  /** 话题介绍 */
  desc: string = '';
  /** 话题热度（如 3.4w） */
  heat: string = '';
  /** 版主昵称列表 */
  moderators: string[] = [];
  /**
   * 头部图（PC 页 intro 的 background-image）。
   * 注意：该图与专区头像同源（方形 LOGO，约 500x500），
   * 官方 App 亦用它作头部背景——放大铺满 + 暗化蒙层即可适配。
   */
  bannerUrl: string = '';
}

/** 用户主页档案（m.hupu.com/user/{puid} 公开页） */
export class UserProfile {
  puid: string = '';
  nickname: string = '';
  header: string = '';
  /** 论坛等级数字 */
  level: number = 0;
  /** 等级文案（如 Lv.3） */
  levelDesc: string = '';
  /** 声望值 */
  reputation: number = 0;
  /** 被点亮数 */
  beLight: number = 0;
  /** 被关注数（粉丝） */
  beFollow: number = 0;
  /** 关注数 */
  follow: number = 0;
  /** 被推荐数 */
  beRecommend: number = 0;
  /** 是否本人（接口 is_self 字段） */
  isSelf: boolean = false;
}

/** 用户主页条目（主题帖 / 回帖统一结构） */
export class UserPostItem {
  tid: string = '';
  /** 主题帖标题；回帖时为空 */
  title: string = '';
  /** 回帖正文；主题帖时为空 */
  content: string = '';
  topicName: string = '';
  lights: number = 0;
  replies: number = 0;
  visits: number = 0;
  time: string = '';
}

/** 用户主页数据包 */
export class UserSpaceData {
  profile: UserProfile = new UserProfile();
  threads: UserPostItem[] = [];
  replies: UserPostItem[] = [];
}
