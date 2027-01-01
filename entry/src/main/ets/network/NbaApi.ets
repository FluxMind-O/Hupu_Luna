import { hilog } from '@kit.PerformanceAnalysisKit';
import { common } from '@kit.AbilityKit';
import { HttpManager, ExtraHeaders } from './HttpManager';
import { SessionManager } from './SessionManager';
import { CacheStore, CachedPayload } from '../database/CacheStore';
import {
  NbaNewsItem,
  MatchItem,
  MatchDay,
  PlayerScoreRow,
  PlayerScoreDetail,
  PlayerScoreComment,
  PlayerCommentPage,
  PlayerScoreSubject,
  ScoreBucket,
  PlayerHeadInfo,
  PlayerStatItem,
  PlayerStageStats,
  PlayerStatSection,
  PlayerSeasonData,
  ShootZone,
  ShootHotMapData,
  AwardItem,
  RankRow,
  RankSection,
  RankCategory
} from '../model/Models';

const BASE: string = 'https://m.hupu.com';

/* ---- m.hupu.com/nba 页面内嵌结构 ---- */

interface NbaNewsDto {
  nid?: string;
  tid?: string;
  title?: string;
  img?: string;
  lights?: number;
  replies?: number;
  publishTime?: string;
}

interface NbaFrontStatusDto {
  id?: number;
  desc?: string;
}

interface NbaMatchDto {
  matchId?: string;
  matchStatus?: string;
  matchStatusChinese?: string;
  frontEndMatchStatus?: NbaFrontStatusDto;
  homeTeamName?: string;
  awayTeamName?: string;
  homeTeamId?: string;
  awayTeamId?: string;
  homeTeamLogo?: string;
  awayTeamLogo?: string;
  homeScore?: number | null;
  awayScore?: number | null;
  matchTime?: string;
  competitionStageDesc?: string;
  score?: string | null;
}

interface NbaRecommendMatchDto {
  matchList?: NbaMatchDto[];
}

interface NbaPagePropsDto {
  /** NBA / CBA 页的资讯字段 */
  newsData?: NbaNewsDto[];
  /** 足球页的资讯字段（与 newsData 同构，仅键名不同） */
  news?: NbaNewsDto[];
  recommendMatch?: NbaRecommendMatchDto;
}

interface NbaPageDataDto {
  pageProps?: NbaPagePropsDto;
}

interface NbaRespDto {
  props?: NbaPageDataDto;
}

/* ---- m.hupu.com/nba/schedule 页面内嵌结构 ---- */

interface NbaMatchDayDto {
  day?: string;
  dayBlock?: string;
  matchList?: NbaMatchDto[];
}

interface NbaSchedulePropsDto {
  gameList?: NbaMatchDayDto[];
}

interface NbaScheduleDataDto {
  pageProps?: NbaSchedulePropsDto;
}

interface NbaScheduleRespDto {
  props?: NbaScheduleDataDto;
}

/* ---- 球员评分评论流（3/7.5.60 playerStaff/latestCommentList，官方 H5 同款 POST） ---- */

interface LatestCommentCursorDto {
  publishTime?: string | null;
}

/** 评论条目（与 roster comment 同套 DTO + 完整楼中楼字段） */
interface ScoreCommentFullDto {
  commentId?: string | null;
  commentUserId?: string | null;
  commentUserName?: string | null;
  commentUserHeadImg?: string | null;
  commentContent?: string | null;
  commentDate?: string | null;
  score?: number | null;
  lightCount?: number | null;
  blackCount?: number | null;
  parentCommentCanSee?: boolean | null;
  parentCommentUserId?: string | null;
  parentCommentUserName?: string | null;
  parentCommentUserHeadImg?: string | null;
  parentCommentContent?: string | null;
  parentCommentId?: string | null;
}

interface LatestCommentResultDto {
  commentDTOList?: ScoreCommentFullDto[] | null;
  cursorMap?: LatestCommentCursorDto | null;
}

interface LatestCommentApiRespDto {
  success?: boolean;
  result?: LatestCommentResultDto | null;
  errorMsg?: string | null;
}

/** 请求体游标（publishTime 翻页） */
class PublishTimeCursor {
  publishTime: string = '';
}

/** latestCommentList 请求体（官方参数集） */
class LatestCommentReqBody {
  matchId: string = '';
  userId: string = '';
  limit: number = 20;
  order: string = '';
  cursorMap: PublishTimeCursor = new PublishTimeCursor();
  playerId: string = '';
  staffId: string = '';
}

/* ---- 球员评分详情（basketball-player-score SSR） ---- */

interface ScoreDetailInfoDto {
  playerId?: string;
  number?: string;
  name?: string;
  alias?: string;
  photo?: string;
  logoUrl?: string;
  mins?: string;
  pts?: number;
  reb?: number;
  asts?: number;
  stl?: number;
  blk?: number;
  twoPoints?: string;
  threePoints?: string;
  ft?: string;
  fgp?: string;
  tpp?: string;
  plusMinus?: string;
  position?: string;
  userScoreAvg?: number;
  userScoreCount?: number;
}

/**
 * 亮回复条目（SSR hotComment / roster comment 的防御性候选字段集）。
 * 官方未公开该数据结构，字段名按虎扑惯例多名单备，命中即展示、不中为空。
 */
interface ScoreHotCommentDto {
  content?: string | null;
  commentContent?: string | null;
  userName?: string | null;
  nickName?: string | null;
  nickname?: string | null;
  avatar?: string | null;
  header?: string | null;
  userHeader?: string | null;
  starLevel?: number | null;
  userStar?: number | null;
  createTime?: string | null;
  timeStr?: string | null;
  lightNum?: number | null;
  lightCount?: number | null;
  location?: string | null;
  province?: string | null;
}

interface ScoreDetailInfoWrapDto {
  playerInfo?: ScoreDetailInfoDto;
  scoreDistribution?: Record<string, number>;
  /** 亮回复：官方形态未知（单条对象/数组/字符串），防御性三态解析 */
  hotComment?: ScoreHotCommentDto | ScoreHotCommentDto[] | string | null;
}

interface ScoreDetailPagePropsDto {
  scoreInfo?: ScoreDetailInfoWrapDto;
}

interface ScoreDetailPropsDto {
  pageProps?: ScoreDetailPagePropsDto;
}

interface ScoreDetailRespDto {
  props?: ScoreDetailPropsDto;
}

/* ---- 球员主页（playerPageHeadInfo / playerSeasonStats） ---- */

interface PlayerHeadDto {
  playerId?: string;
  name?: string;
  alias?: string;
  eng_name?: string;
  nick?: string;
  number?: string;
  position?: string;
  age?: string;
  height?: string;
  weight?: string;
  country?: string;
  college_school?: string;
  draft_year?: number;
  draftRound?: number;
  draftPick?: number;
  salary?: number;
  contractDetails?: string;
  teamName?: string;
  teamLogoLink?: string;
  photo?: string;
  birth_date?: string;
}

interface PlayerHeadResultDto {
  player?: PlayerHeadDto;
}

interface PlayerHeadRespDto {
  result?: PlayerHeadResultDto;
}

interface StatItemDto {
  name?: string;
  cnName?: string;
  quota?: string;
  rank?: number | null;
  url?: string | null;
  leagueAvgValue?: string | null;
  leagueMaxValue?: string | null;
}

interface DimensionDto {
  name?: string;
  cnName?: string;
  competitionStagePackListMap?: Record<string, StatItemDto[]>;
  /** 生涯数据接口的阶段 Map 键名带 Type */
  competitionStageTypePackListMap?: Record<string, StatItemDto[]>;
}

interface SeasonStatsResultDto {
  season?: string;
  anchorCompetitionStageType?: string;
  dataDimensionMap?: Record<string, DimensionDto>;
}

interface SeasonStatsRespDto {
  result?: SeasonStatsResultDto;
}

interface CareerStatsResultDto {
  dataDimensionMap?: Record<string, DimensionDto>;
}

interface CareerStatsRespDto {
  result?: CareerStatsResultDto;
}

/* ---- 投篮热图 / 荣誉 ---- */

interface ShootAreaDto {
  areaId?: string;
  fgs?: string;
  fgm?: string;
  fgp?: string;
  level?: string;
  color?: string;
}

interface ShootSeasonDto {
  season?: string;
}

interface ShootStageItemDto {
  competitionSeasonType?: ShootSeasonDto;
  competitionStageTypeName?: string;
}

interface ShootHotResultDto {
  shootAreaDTOList?: ShootAreaDto[];
  competitionSeasonStageType?: ShootStageItemDto;
  competitionSeasonStageTypeList?: ShootStageItemDto[];
  last_update?: string | null;
}

interface ShootHotRespDto {
  result?: ShootHotResultDto;
}

interface AwardDetailDto {
  season?: string;
  awardDate?: string;
}

interface AwardItemDto {
  awardDesc?: string;
  awardCount?: number;
  awardDetailList?: AwardDetailDto[];
}

interface AwardResultDto {
  awardSummaryList?: AwardItemDto[];
}

interface AwardRespDto {
  result?: AwardResultDto;
}

/* ---- 球员评分（games.mobileapi.hupu.com，无需签名） ---- */

interface ScoreStatsDto {
  playerId?: string;
  teamId?: string;
  number?: string;
  name?: string;
  alias?: string;
  photo?: string;
  logoUrl?: string;
  mins?: string;
  pts?: number;
  reb?: number;
  asts?: number;
  stl?: number;
  blk?: number;
  fgp?: string;
  position?: string;
  starter?: number;
  userScoreAvg?: number | null;
  userScoreCount?: number | null;
  /** 评分分布（官方 App 同款 {"2":n,"4":n,"6":n,"8":n,"10":n}） */
  scoreDistribution?: Record<string, number> | null;
}

interface ScoreCommentDto {
  commentContent?: string | null;
  content?: string | null;
  userName?: string | null;
  nickName?: string | null;
  nickname?: string | null;
  avatar?: string | null;
  header?: string | null;
  userHeader?: string | null;
  starLevel?: number | null;
  userStar?: number | null;
  createTime?: string | null;
  timeStr?: string | null;
  lightNum?: number | null;
  lightCount?: number | null;
  location?: string | null;
  province?: string | null;
}

interface ScorePlayerDto {
  playerOrStaffId?: string;
  stats?: ScoreStatsDto;
  comment?: ScoreCommentDto;
}

interface ScoreResultDto {
  players?: ScorePlayerDto[];
}

interface ScoreApiRespDto {
  result?: ScoreResultDto;
  success?: boolean;
}

/* ---- 官方新评分体系 bplcommentapi（评分详情分布 + 热评 + 评论流 + 楼中楼） ---- */

interface BplScoreInfoDto {
  bizId?: string | number;
  bizType?: string;
  name?: string;
  scoreAvg?: number | null;
  scorePersonCount?: number | null;
  commentCount?: number | null;
  scoreDistribution?: Record<string, number> | null;
  bgColor?: string | null;
  image?: string[] | null;
  infoJson?: Record<string, Object> | null;
}

interface BplTreeDataDto {
  nodeId?: number;
  detail?: BplScoreInfoDto | null;
}

interface BplTreeRespDto {
  code?: number;
  msg?: string;
  success?: boolean;
  data?: BplTreeDataDto | null;
}

interface BplNodeWrapDto {
  nodeId?: number;
  node?: BplScoreInfoDto | null;
  subNodes?: BplNodeWrapDto[] | null;
}

interface BplNodePageDto {
  data?: BplNodeWrapDto[] | null;
  totalCount?: number;
}

interface BplGroupDataDto {
  nodePageResult?: BplNodePageDto | null;
}

interface BplGroupRespDto {
  code?: number;
  msg?: string;
  success?: boolean;
  data?: BplGroupDataDto | null;
}

interface BplCommentImgDto {
  commentContent?: string | null;
  commentContentType?: string | null;
}

interface BplCommentDto {
  commentId?: string | number;
  commentUserId?: string | number;
  commentUserName?: string | null;
  commentUserHeadImg?: string | null;
  commentContent?: string | null;
  commentDate?: string | null;
  lightCount?: number | null;
  score?: number | null;
  ipLocation?: string | null;
  publishTime?: number | null;
  parentCommentCanSee?: boolean | null;
  parentCommentUserName?: string | null;
  parentCommentContent?: string | null;
  subCommentCount?: number | null;
  subCommentList?: BplCommentDto[] | null;
  commentContentImages?: BplCommentImgDto[] | null;
}

interface BplCursorDto {
  publishTime?: number | null;
}

interface BplCommentPageDataDto {
  comments?: BplCommentDto[] | null;
  cursor?: BplCursorDto | null;
  commentCount?: number | null;
  hasMore?: boolean | null;
}

interface BplCommentRespDto {
  code?: number;
  msg?: string | null;
  success?: boolean;
  data?: BplCommentPageDataDto | null;
}

interface BplHotRespDto {
  code?: number;
  msg?: string | null;
  success?: boolean;
  data?: BplCommentDto[] | null;
}

class BmProbe {
  bn: number = 0;
  nodeId: number = 0;
  matchId: string = '';
  matchTime: number = 0;
  info: Record<string, Object> | null = null;
}

interface MatchInfoLiteDto {
  beginTime?: number | null;
}

interface MatchInfoLiteRespDto {
  result?: MatchInfoLiteDto | null;
}

/* ---- 球队榜/球员榜（m.hupu.com 榜单页 + games.mobileapi 排行接口） ---- */

interface RankStandingRowDto {
  rank?: number;
  teamId?: string;
  teamName?: string;
  teamShortName?: string;
  logoLink?: string;
  won?: number;
  lost?: number;
  winRate?: string;
  gb?: string;
  strk?: string;
  strkDesc?: string;
  divWins?: number;
  divLosses?: number;
  confWins?: number;
  confLosses?: number;
  divGb?: string;
}

interface RankDivGroupDto {
  title?: string;
  data?: RankStandingRowDto[];
}

interface RankStandingSectionDto {
  name?: string;
  title?: string;
  rank_type?: string;
  rankType?: string;
  data?: RankStandingRowDto[] | RankDivGroupDto[];
}

interface RankAllUrlDto {
  name?: string;
  chineseName?: string;
  engName?: string;
  data?: Object[];
  allUrl?: string;
}

interface RankPagePropsDto {
  standingDatas?: RankStandingSectionDto[];
  datas?: RankAllUrlDto[];
}

interface RankPropsDto {
  pageProps?: RankPagePropsDto;
}

interface RankPageRespDto {
  props?: RankPropsDto;
}

interface TeamStatRowDto {
  rank?: number;
  teamId?: string;
  teamName?: string;
  teamShortName?: string;
  logoUrl?: string;
  value?: string;
}

interface TeamStatRespDto {
  name?: string;
  rankType?: string;
  data?: TeamStatRowDto[];
  errorCode?: string;
  errorMsg?: string;
}

interface PlayerRankRowDto {
  rank?: number;
  playerId?: string;
  playerName?: string;
  photo?: string;
  teamId?: string;
  teamName?: string;
  teamShortName?: string;
  value?: string;
  pts?: string;
  reb?: string;
  ast?: string;
  stl?: string;
  data_name?: string;
  val?: number;
  avg_plus_minus?: string;
}

interface PlayerRankResultDto {
  engName?: string;
  chineseName?: string;
  rankInfoList?: PlayerRankRowDto[];
}

interface PlayerRankRespDto {
  errorCode?: string;
  errorMsg?: string;
  result?: PlayerRankResultDto;
}

/** 日榜请求元信息（球队名） */
class DailyTeamMeta {
  team: string = '';
}

/** 日榜本地聚合用的球员单场数据 */
class DailyPlayer {
  id: string = '';
  name: string = '';
  photo: string = '';
  team: string = '';
  pts: number = 0;
  reb: number = 0;
  ast: number = 0;
  stl: number = 0;
  blk: number = 0;
}

/** NBA 模块接口（数据来自 m.hupu.com 页面内嵌 JSON） */
export class NbaApi {
  /** 当前 NBA 赛季字符串（如 2026-2027）：8 月起进入新赛季 */
  static currentNbaSeason(): string {
    const now: Date = new Date();
    const y: number = now.getFullYear();
    const m: number = now.getMonth() + 1;
    const start: number = m >= 8 ? y : y - 1;
    return `${start}-${start + 1}`;
  }

  /** NBA 球队榜数据：战绩分组（东/西部+分区）+ 球队统计分类列表 */
  static async getTeamRankPage(): Promise<RankPagePropsDto> {
    const html: string = await HttpManager.get(`${BASE}/nba/team-rank`);
    const resp: RankPageRespDto = JSON.parse(NbaApi.extractNextData(html)) as RankPageRespDto;
    const pp: RankPagePropsDto | undefined = resp.props?.pageProps;
    if (!pp) {
      throw new Error('球队榜数据为空');
    }
    return pp;
  }

  /** 战绩分组解析为统一 sections（东部/西部/分区） */
  static buildStandingSections(pp: RankPagePropsDto): RankSection[] {
    const out: RankSection[] = [];
    const list: RankStandingSectionDto[] = pp.standingDatas ?? [];
    for (let i: number = 0; i < list.length; i++) {
      const s: RankStandingSectionDto = list[i];
      const type: string = s.rank_type ?? s.rankType ?? '';
      if (type === 'E' || type === 'W') {
        const sec: RankSection = new RankSection();
        sec.key = `standing_${type}`;
        sec.title = s.name ?? s.title ?? (type === 'E' ? '东部排行' : '西部排行');
        sec.isStanding = true;
        const rows = (s.data ?? []) as RankStandingRowDto[];
        for (let j: number = 0; j < rows.length; j++) {
          const d: RankStandingRowDto = rows[j];
          const row: RankRow = new RankRow();
          row.rank = d.rank ?? j + 1;
          row.id = d.teamId ?? '';
          row.name = d.teamName ?? d.teamShortName ?? '';
          row.logo = NbaApi.fixLogo(d.logoLink ?? '');
          row.col1 = `${d.won ?? 0}-${d.lost ?? 0}`;
          row.col2 = `${d.winRate ?? '-'}/${d.gb ?? '-'}`;
          row.col3 = d.strkDesc ?? '';
          sec.rows.push(row);
        }
        out.push(sec);
      } else if (type === 'divRank') {
        const groups = (s.data ?? []) as RankDivGroupDto[];
        for (let g: number = 0; g < groups.length; g++) {
          const grp: RankDivGroupDto = groups[g];
          const sec: RankSection = new RankSection();
          sec.key = `div_${g}`;
          sec.title = grp.title ?? '分区排行';
          sec.isStanding = true;
          const rows = grp.data ?? [];
          for (let j: number = 0; j < rows.length; j++) {
            const d: RankStandingRowDto = rows[j];
            const row: RankRow = new RankRow();
            row.rank = d.rank ?? j + 1;
            row.id = d.teamId ?? '';
            row.name = d.teamName ?? d.teamShortName ?? '';
            row.logo = NbaApi.fixLogo(d.logoLink ?? '');
            row.col1 = `${d.won ?? 0}-${d.lost ?? 0}`;
            row.col2 = `${d.confWins ?? 0}-${d.confLosses ?? 0}`;
            row.col3 = `${d.divWins ?? 0}-${d.divLosses ?? 0}`;
            sec.rows.push(row);
          }
          out.push(sec);
        }
      }
    }
    return out;
  }

  /** 球队统计分类（从页面 datas[].allUrl 中解析 rankType，与官方侧栏一致） */
  static buildTeamStatCategories(pp: RankPagePropsDto): RankCategory[] {
    const out: RankCategory[] = [];
    const list: RankAllUrlDto[] = pp.datas ?? [];
    for (let i: number = 0; i < list.length; i++) {
      const d: RankAllUrlDto = list[i];
      const name: string = d.name ?? d.chineseName ?? '';
      const url: string = d.allUrl ?? '';
      const key: string = NbaApi.queryParam(url, 'rankType');
      if (name.length === 0 || key.length === 0) {
        continue;
      }
      const c: RankCategory = new RankCategory();
      c.key = key;
      c.name = name;
      c.remote = true;
      out.push(c);
    }
    return out;
  }

  /** 拉取球队单项统计榜（30 队） */
  static async getTeamStatRank(rankType: string): Promise<RankRow[]> {
    const season: string = NbaApi.currentNbaSeason();
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/teamSeasonStatsRank?rankType=${rankType}` +
        `&leagueType=NBA&matchType=REGULAR&season=${season}&competitionLeagueType=NBA` +
        `&competitionType=NBA&competitionStageType=REGULAR`;
    const resp: TeamStatRespDto = await HttpManager.getJson<TeamStatRespDto>(url);
    const list: TeamStatRowDto[] = resp.data ?? [];
    const out: RankRow[] = [];
    for (let i: number = 0; i < list.length; i++) {
      const d: TeamStatRowDto = list[i];
      const row: RankRow = new RankRow();
      row.rank = d.rank ?? i + 1;
      row.id = d.teamId ?? '';
      row.name = d.teamShortName ?? d.teamName ?? '';
      row.logo = NbaApi.fixLogo(d.logoUrl ?? '');
      row.value = d.value ?? '';
      out.push(row);
    }
    if (out.length === 0) {
      throw new Error('暂无球队统计数据');
    }
    return out;
  }

  /** 球员榜基础分类（来自 H5 player-rank 页 datas，顺序与官方一致） */
  static async getPlayerRankBasicCategories(): Promise<RankCategory[]> {
    const html: string = await HttpManager.get(`${BASE}/nba/player-rank`);
    const resp: RankPageRespDto = JSON.parse(NbaApi.extractNextData(html)) as RankPageRespDto;
    const list: RankAllUrlDto[] = resp.props?.pageProps?.datas ?? [];
    const out: RankCategory[] = [];
    for (let i: number = 0; i < list.length; i++) {
      const d: RankAllUrlDto = list[i];
      const name: string = d.chineseName ?? '';
      const key: string = d.engName ?? '';
      if (name.length === 0 || key.length === 0) {
        continue;
      }
      const c: RankCategory = new RankCategory();
      c.key = key;
      c.name = name;
      c.remote = true;
      out.push(c);
    }
    return out;
  }

  /** 球员榜进阶分类（字段名取自官方 playerSeasonStats advanced 维度，实测可用） */
  static playerAdvancedCategories(): RankCategory[] {
    const defs: string[][] = [
      ['advanced.ortg', '进攻效率'],
      ['advanced.drtg', '防守效率'],
      ['advanced.nrtg', '净效率'],
      ['advanced.astp', '助攻率'],
      ['advanced.astTo', '助攻失误比'],
      ['advanced.astRatio', '助攻比率'],
      ['advanced.orebp', '前场篮板率'],
      ['advanced.drebp', '后场篮板率'],
      ['advanced.rebp', '篮板率'],
      ['advanced.efgp', '有效命中率'],
      ['advanced.tsp', '真实命中率'],
      ['advanced.usgp', '回合占有率'],
      ['advanced.pace', '回合数'],
      ['advanced.pie', '比赛贡献值']
    ];
    const out: RankCategory[] = [];
    for (let i: number = 0; i < defs.length; i++) {
      const c: RankCategory = new RankCategory();
      c.key = defs[i][0];
      c.name = defs[i][1];
      c.remote = true;
      out.push(c);
    }
    return out;
  }

  /** 新秀榜分类（仅基础项，实测有数据） */
  static playerRookieCategories(): RankCategory[] {
    const defs: string[][] = [
      ['basic.minAvg', '时间'],
      ['basic.ptsAvg', '得分'],
      ['basic.rebAvg', '篮板'],
      ['basic.astAvg', '助攻'],
      ['basic.stlAvg', '抢断'],
      ['basic.blkAvg', '盖帽'],
      ['basic.toAvg', '失误'],
      ['basic.fgp', '投篮命中率'],
      ['basic.tpp', '三分命中率'],
      ['basic.tpm', '三分球进球数'],
      ['basic.ftp', '罚球命中率']
    ];
    const out: RankCategory[] = [];
    for (let i: number = 0; i < defs.length; i++) {
      const c: RankCategory = new RankCategory();
      c.key = defs[i][0];
      c.name = defs[i][1];
      c.remote = true;
      out.push(c);
    }
    return out;
  }

  /**
   * 球员单项赛季榜。
   * playerType: normal=常规球员 / rookie=新秀
   */
  static async getPlayerRank(rankType: string, playerType: string): Promise<RankRow[]> {
    const season: string = NbaApi.currentNbaSeason();
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/playerSingleDimensionSeasonRank` +
        `?leagueType=NBA&competitionLeagueType=NBA&competitionType=NBA&competitionStageType=REGULAR` +
        `&season=${season}&rankType=${rankType}&playerType=${playerType}&pageNo=1`;
    const resp: PlayerRankRespDto = await HttpManager.getJson<PlayerRankRespDto>(url);
    const list: PlayerRankRowDto[] = resp.result?.rankInfoList ?? [];
    const out: RankRow[] = [];
    for (let i: number = 0; i < list.length; i++) {
      const d: PlayerRankRowDto = list[i];
      const row: RankRow = new RankRow();
      row.rank = d.rank ?? i + 1;
      row.id = d.playerId ?? '';
      row.name = d.playerName ?? '';
      row.logo = d.photo ?? '';
      row.sub = d.teamShortName ?? d.teamName ?? '';
      const statParts: string[] = [];
      if (d.pts !== undefined && d.pts.length > 0) {
        statParts.push(`${d.pts}分`);
      }
      if (d.reb !== undefined && d.reb.length > 0) {
        statParts.push(`${d.reb}板`);
      }
      if (d.ast !== undefined && d.ast.length > 0) {
        statParts.push(`${d.ast}助`);
      }
      row.extra = statParts.join(' ');
      row.value = d.value ?? '';
      row.isPlayer = true;
      out.push(row);
    }
    if (out.length === 0) {
      throw new Error('暂无榜单数据');
    }
    return out;
  }

  /**
   * 日榜：用当天赛程 + 各场球员单场数据本地聚合排序（官方未提供全联盟单日榜接口）。
   * 只统计已有比分的场次，返回各分类前 10。
   */
  static async getDailyRankSections(): Promise<RankSection[]> {
    const days: MatchDay[] = await NbaApi.getSchedule();
    const today: string = NbaApi.todayYmd();
    let day: MatchDay | null = null;
    for (let i: number = 0; i < days.length; i++) {
      if (days[i].day === today) {
        day = days[i];
        break;
      }
    }
    if (day === null) {
      // 今天不在赛程列表：取最近一个已开赛且有比分的比赛日
      for (let i: number = days.length - 1; i >= 0; i--) {
        if (days[i].day <= today) {
          day = days[i];
          break;
        }
      }
    }
    if (day === null) {
      throw new Error('今日暂无比赛');
    }
    const matches: MatchItem[] = [];
    for (let i: number = 0; i < day.matches.length; i++) {
      const m: MatchItem = day.matches[i];
      if (m.homeScore.length > 0 || m.awayScore.length > 0) {
        matches.push(m);
      }
    }
    if (matches.length === 0) {
      throw new Error('今日比赛尚未开始');
    }
    const all: DailyPlayer[] = [];
    const tasks: Promise<PlayerScoreRow[]>[] = [];
    const meta: DailyTeamMeta[] = [];
    for (let i: number = 0; i < matches.length; i++) {
      const m: MatchItem = matches[i];
      tasks.push(NbaApi.getMatchScores(m.matchId, m.homeTeamId).catch((): PlayerScoreRow[] => []));
      const hm: DailyTeamMeta = new DailyTeamMeta();
      hm.team = m.homeName;
      meta.push(hm);
      tasks.push(NbaApi.getMatchScores(m.matchId, m.awayTeamId).catch((): PlayerScoreRow[] => []));
      const am: DailyTeamMeta = new DailyTeamMeta();
      am.team = m.awayName;
      meta.push(am);
    }
    const results: PlayerScoreRow[][] = await Promise.all(tasks);
    for (let i: number = 0; i < results.length; i++) {
      const list: PlayerScoreRow[] = results[i];
      const team: string = meta[i].team;
      for (let j: number = 0; j < list.length; j++) {
        const p: PlayerScoreRow = list[j];
        // 未出场的替补（数据全 0）不进日榜
        if (p.pts === 0 && p.reb === 0 && p.ast === 0) {
          continue;
        }
        const dp: DailyPlayer = new DailyPlayer();
        dp.id = p.playerId;
        dp.name = p.name;
        dp.photo = p.photo;
        dp.team = team;
        dp.pts = p.pts;
        dp.reb = p.reb;
        dp.ast = p.ast;
        dp.stl = p.stl;
        dp.blk = p.blk;
        all.push(dp);
      }
    }
    if (all.length === 0) {
      throw new Error('暂无今日数据');
    }
    const defs: string[][] = [
      ['pts', '得分'],
      ['reb', '篮板'],
      ['ast', '助攻'],
      ['stl', '抢断'],
      ['blk', '盖帽']
    ];
    const sections: RankSection[] = [];
    for (let c: number = 0; c < defs.length; c++) {
      const key: string = defs[c][0];
      const sorted: DailyPlayer[] = all.slice().sort((a: DailyPlayer, b: DailyPlayer): number => {
        return NbaApi.dailyVal(b, key) - NbaApi.dailyVal(a, key);
      });
      const sec: RankSection = new RankSection();
      sec.key = `daily_${key}`;
      sec.title = `${defs[c][1]}排行榜`;
      const limit: number = sorted.length < 10 ? sorted.length : 10;
      for (let i: number = 0; i < limit; i++) {
        const p: DailyPlayer = sorted[i];
        const row: RankRow = new RankRow();
        row.rank = i + 1;
        row.id = p.id;
        row.name = p.name;
        row.logo = p.photo;
        row.sub = `${p.team} · ${p.pts}分 ${p.reb}板 ${p.ast}助`;
        row.value = `${NbaApi.dailyVal(p, key)}`;
        row.isPlayer = true;
        sec.rows.push(row);
      }
      sections.push(sec);
    }
    return sections;
  }

  private static dailyVal(p: DailyPlayer, key: string): number {
    if (key === 'pts') {
      return p.pts;
    }
    if (key === 'reb') {
      return p.reb;
    }
    if (key === 'ast') {
      return p.ast;
    }
    if (key === 'stl') {
      return p.stl;
    }
    return p.blk;
  }

  private static todayYmd(): string {
    const now: Date = new Date();
    const y: number = now.getFullYear();
    const m: number = now.getMonth() + 1;
    const d: number = now.getDate();
    return `${y}${m < 10 ? '0' + m : m}${d < 10 ? '0' + d : d}`;
  }

  private static fixLogo(url: string): string {
    if (url.indexOf('//') === 0) {
      return `https:${url}`;
    }
    return url;
  }

  private static queryParam(url: string, key: string): string {
    const i: number = url.indexOf(`${key}=`);
    if (i < 0) {
      return '';
    }
    const s: number = i + key.length + 1;
    let e: number = url.indexOf('&', s);
    if (e < 0) {
      e = url.length;
    }
    return url.substring(s, e);
  }

  /** NBA 资讯流 */
  static async getNews(): Promise<NbaNewsItem[]> {
    return NbaApi.getLeagueNews('nba');
  }

  /**
   * 联盟官方资讯流（m 站频道页内嵌数据）。
   * source：'nba' → /nba（newsData）/ 'cba' → /cba（newsData）/ 'soccer' → /soccer（news）。
   * 说明：m 站仅有 nba / cba / soccer 三个官方资讯页，
   * 其余话题（乒乓球、网球、影视等）无官方资讯源，只能走帖子流。
   * 注：置顶类条目 type=LINK 且 tid 为 null（App 内深链，本应用不可跳转），
   * 这类条目仍展示标题，点击无响应；普通条目 tid 有效可进帖子详情。
   */
  static async getLeagueNews(source: string): Promise<NbaNewsItem[]> {
    let path: string = '/nba';
    if (source === 'cba') {
      path = '/cba';
    } else if (source === 'soccer') {
      path = '/soccer';
    }
    const html: string = await HttpManager.get(`${BASE}${path}`);
    const json: string = NbaApi.extractNextData(html);
    const resp = JSON.parse(json) as NbaRespDto;
    const pp = resp.props?.pageProps;
    // NBA/CBA 用 newsData，足球页用 news（同构异构名）
    const list = pp?.newsData ?? pp?.news;
    const result: NbaNewsItem[] = [];
    if (!list) {
      throw new Error('资讯数据为空');
    }
    for (const d of list) {
      const item: NbaNewsItem = new NbaNewsItem();
      item.nid = d.nid ?? '';
      item.tid = d.tid ?? '';
      item.title = d.title ?? '';
      item.img = d.img ?? '';
      item.lights = d.lights ?? 0;
      item.replies = d.replies ?? 0;
      item.publishTime = d.publishTime ?? '';
      result.push(item);
    }
    return result;
  }

  /** 赛程/比分（按比赛日分组） */
  static async getSchedule(): Promise<MatchDay[]> {
    const html: string = await HttpManager.get(`${BASE}/nba/schedule`);
    const json: string = NbaApi.extractNextData(html);
    const resp = JSON.parse(json) as NbaScheduleRespDto;
    const gameList = resp.props?.pageProps?.gameList;
    const result: MatchDay[] = [];
    if (!gameList) {
      throw new Error('赛程数据为空');
    }
    for (const g of gameList) {
      const day: MatchDay = new MatchDay();
      day.day = g.day ?? '';
      day.dayLabel = g.dayBlock ?? '';
      const matches = g.matchList ?? [];
      for (const m of matches) {
        day.matches.push(NbaApi.mapMatch(m));
      }
      if (day.matches.length > 0) {
        result.push(day);
      }
    }
    return result;
  }

  /** CBA 赛程/比分（与 NBA 同构） */
  static async getCbaSchedule(): Promise<MatchDay[]> {
    const html: string = await HttpManager.get(`${BASE}/cba/schedule`);
    const json: string = NbaApi.extractNextData(html);
    const resp = JSON.parse(json) as NbaScheduleRespDto;
    const gameList = resp.props?.pageProps?.gameList;
    const result: MatchDay[] = [];
    if (!gameList) {
      throw new Error('赛程数据为空');
    }
    for (const g of gameList) {
      const day: MatchDay = new MatchDay();
      day.day = g.day ?? '';
      day.dayLabel = g.dayBlock ?? '';
      const matches = g.matchList ?? [];
      for (const m of matches) {
        day.matches.push(NbaApi.mapMatch(m));
      }
      if (day.matches.length > 0) {
        result.push(day);
      }
    }
    return result;
  }

  /** 投篮热图（stage: REGULAR / PLAYOFF） */
  static async getShootHotMap(playerId: string, leagueType: string, stage: string): Promise<ShootHotMapData> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/shootHotMap?playerId=${playerId}` +
        `&competitionLeagueType=${leagueType}&competitionType=${leagueType}&competitionStageType=${stage}`;
    const resp = await HttpManager.getJson<ShootHotRespDto>(url);
    const r = resp.result;
    const result: ShootHotMapData = new ShootHotMapData();
    result.lastUpdate = r?.last_update ?? '';
    result.season = r?.competitionSeasonStageType?.competitionSeasonType?.season ?? '';
    const stageList = r?.competitionSeasonStageTypeList ?? [];
    for (const s of stageList) {
      const key: string = s.competitionStageTypeName ?? '';
      if (key.length > 0 && result.stageTypes.indexOf(key) < 0) {
        result.stageTypes.push(key);
      }
    }
    const list = r?.shootAreaDTOList;
    if (!list) {
      return result;
    }
    for (const d of list) {
      const z: ShootZone = new ShootZone();
      z.areaId = NbaApi.toIntSafe(d.areaId);
      z.fgs = NbaApi.toIntSafe(d.fgs);
      z.fgm = NbaApi.toIntSafe(d.fgm);
      z.fgp = d.fgp ?? '';
      z.level = NbaApi.toIntSafe(d.level);
      z.color = d.color ?? '';
      result.zones.push(z);
    }
    return result;
  }

  /** 球员荣誉列表 */
  static async getPlayerAwards(playerId: string, leagueType: string): Promise<AwardItem[]> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/playerAwardList?playerId=${playerId}` +
        `&competitionLeagueType=${leagueType}&competitionType=${leagueType}`;
    const resp = await HttpManager.getJson<AwardRespDto>(url);
    const list = resp.result?.awardSummaryList;
    const result: AwardItem[] = [];
    if (!list) {
      return result;
    }
    for (const d of list) {
      const item: AwardItem = new AwardItem();
      item.name = d.awardDesc ?? '';
      item.count = d.awardCount ?? 0;
      const details = d.awardDetailList ?? [];
      for (const dd of details) {
        const text: string = (dd.awardDate && dd.awardDate.length > 0) ? dd.awardDate : (dd.season ?? '');
        if (text.length > 0) {
          item.dates.push(text);
        }
      }
      result.push(item);
    }
    return result;
  }

  private static toIntSafe(v: string | undefined): number {
    if (!v) {
      return 0;
    }
    const n: number = Number.parseInt(v);
    return Number.isNaN(n) ? 0 : n;
  }

  /** 球员头部信息（资料页头部） */
  static async getPlayerHeadInfo(playerId: string, leagueType: string): Promise<PlayerHeadInfo> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/playerPageHeadInfo?playerId=${playerId}&leagueType=${leagueType}`;
    const resp = await HttpManager.getJson<PlayerHeadRespDto>(url);
    const p = resp.result?.player;
    const info: PlayerHeadInfo = new PlayerHeadInfo();
    if (!p || !p.playerId) {
      throw new Error('暂无球员资料');
    }
    info.playerId = p.playerId ?? '';
    info.name = p.name ?? '';
    info.alias = p.alias ?? '';
    info.engName = p.eng_name ?? '';
    info.nick = p.nick ?? '';
    info.number = p.number ?? '';
    info.position = p.position ?? '';
    info.age = p.age ?? '';
    info.height = p.height != null ? `${p.height}` : '';
    info.weight = p.weight != null ? `${p.weight}` : '';
    info.country = p.country ?? '';
    info.college = p.college_school ?? '';
    info.draftYear = p.draft_year === undefined || p.draft_year === null ? '' : `${p.draft_year}`;
    info.draftRound = p.draftRound ?? 0;
    info.draftPick = p.draftPick ?? 0;
    info.salary = p.salary ?? 0;
    info.contract = p.contractDetails ?? '';
    info.teamName = p.teamName ?? '';
    info.teamLogo = p.teamLogoLink ?? '';
    info.photo = p.photo ?? '';
    info.birthDate = p.birth_date ?? '';
    return info;
  }

  /** 球员赛季数据（基础/进阶等全部维度 × 季前/常规/季后，含联盟排名） */
  static async getPlayerSeasonStats(playerId: string, leagueType: string): Promise<PlayerSeasonData> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/playerSeasonStats?playerId=${playerId}` +
        `&competitionLeagueType=${leagueType}&competitionType=${leagueType}`;
    const resp = await HttpManager.getJson<SeasonStatsRespDto>(url);
    const r = resp.result;
    const data: PlayerSeasonData = new PlayerSeasonData();
    if (!r || !r.dataDimensionMap) {
      throw new Error('暂无赛季数据');
    }
    data.season = r.season ?? '';
    data.anchorStage = r.anchorCompetitionStageType ?? '';
    const map: Record<string, DimensionDto> = r.dataDimensionMap;
    for (const key of Object.keys(map)) {
      const dim: DimensionDto | undefined = map[key];
      if (!dim || !dim.competitionStagePackListMap) {
        continue;
      }
      const section: PlayerStatSection = new PlayerStatSection();
      section.key = dim.name && dim.name.length > 0 ? dim.name : key;
      section.title = dim.cnName && dim.cnName.length > 0 ? dim.cnName : NbaApi.dimFallbackTitle(key);
      section.rankPrefix = '联盟第';
      section.stages = NbaApi.mapStages(dim.competitionStagePackListMap);
      const enc: string[] = NbaApi.encyclFor(section.key, leagueType);
      section.encyclTitle = enc[0];
      section.encyclTid = enc[1];
      data.sections.push(section);
    }
    return data;
  }

  /** 球员生涯数据（生涯最高 max / 生涯总数 basic × 常规/季后，排名为历史排名） */
  static async getPlayerCareerStats(playerId: string, leagueType: string): Promise<PlayerStatSection[]> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/playerCareerStats?playerId=${playerId}` +
        `&competitionLeagueType=${leagueType}&competitionType=${leagueType}`;
    const resp = await HttpManager.getJson<CareerStatsRespDto>(url);
    const map = resp.result?.dataDimensionMap;
    const result: PlayerStatSection[] = [];
    if (!map) {
      return result;
    }
    for (const key of Object.keys(map)) {
      const dim: DimensionDto | undefined = map[key];
      if (!dim || !dim.competitionStageTypePackListMap) {
        continue;
      }
      const section: PlayerStatSection = new PlayerStatSection();
      section.key = dim.name && dim.name.length > 0 ? dim.name : key;
      section.title = dim.cnName && dim.cnName.length > 0 ? dim.cnName :
        (section.key === 'max' ? '生涯最高' : '生涯总数');
      section.rankPrefix = section.key === 'basic' ? '历史第' : '';
      section.stages = NbaApi.mapStages(dim.competitionStageTypePackListMap);
      result.push(section);
    }
    return result;
  }

  private static dimFallbackTitle(key: string): string {
    switch (key) {
      case 'basic': return '基础数据';
      case 'advanced': return '进阶数据';
      case 'criticalMoment': return '关键时刻';
      case 'hustle': return '拼抢数据';
      default: return key;
    }
  }

  /** 虎扑篮球百科说明对应的站内帖子（与官方 H5 一致），无说明返回 ['', ''] */
  private static encyclFor(key: string, leagueType: string): string[] {
    switch (key) {
      case 'basic':
        return leagueType === 'NBA' ? ['NBA数据排行榜上榜规则', '29283002'] : ['', ''];
      case 'advanced':
        return ['有效命中率等进阶数据说明', '29355973'];
      case 'criticalMoment':
        return leagueType === 'NBA' ? ['什么是关键时刻', '29282809'] : ['', ''];
      case 'hustle':
        return leagueType === 'NBA' ? ['干扰投篮、截断等拼抢数据说明', '29282943'] : ['', ''];
      default:
        return ['', ''];
    }
  }

  private static mapStages(pack: Record<string, StatItemDto[]>): PlayerStageStats[] {
    const result: PlayerStageStats[] = [];
    for (const key of ['PRESEASON', 'REGULAR', 'PLAYOFF']) {
      const arr = pack[key];
      if (!arr) {
        continue;
      }
      const stage: PlayerStageStats = new PlayerStageStats();
      stage.stage = key;
      stage.label = NbaApi.stageLabel(key);
      for (const it of arr) {
        const item: PlayerStatItem = new PlayerStatItem();
        item.name = it.name ?? '';
        item.cnName = it.cnName ?? '';
        item.quota = it.quota ?? '';
        item.rank = it.rank ?? 0;
        item.url = it.url ?? '';
        item.leagueAvg = it.leagueAvgValue ?? '';
        item.leagueMax = it.leagueMaxValue ?? '';
        stage.items.push(item);
      }
      if (stage.items.length > 0) {
        result.push(stage);
      }
    }
    return result;
  }

  private static stageLabel(stage: string): string {
    if (stage === 'PRESEASON') {
      return '季前赛';
    }
    if (stage === 'REGULAR') {
      return '常规赛';
    }
    if (stage === 'PLAYOFF') {
      return '季后赛';
    }
    return stage;
  }

  /** 亮回复 DTO → 模型（候选字段逐一回退） */
  private static mapHotComment(c: ScoreHotCommentDto): PlayerScoreComment {
    const m: PlayerScoreComment = new PlayerScoreComment();
    m.content = c.content ?? c.commentContent ?? '';
    m.userName = c.userName ?? c.nickName ?? c.nickname ?? '';
    m.avatar = c.avatar ?? c.header ?? c.userHeader ?? '';
    m.score = (c.starLevel ?? c.userStar ?? 0) * 2;
    m.timeText = c.createTime ?? c.timeStr ?? '';
    m.lightCount = c.lightNum ?? c.lightCount ?? 0;
    m.location = c.location ?? c.province ?? '';
    return m;
  }

  /** 球员评分详情（含评分分布分档，来自 basketball-player-score SSR 页面） */
  static async getPlayerScoreDetail(matchId: string, playerId: string): Promise<PlayerScoreDetail> {
    const url: string = `${BASE}/basketball-player-score?id=${playerId}&matchId=${matchId}&role=player`;
    const html: string = await HttpManager.get(url);
    const json: string = NbaApi.extractNextData(html);
    const resp = JSON.parse(json) as ScoreDetailRespDto;
    const info = resp.props?.pageProps?.scoreInfo?.playerInfo;
    const detail: PlayerScoreDetail = new PlayerScoreDetail();
    if (!info || !info.playerId) {
      throw new Error('暂无该球员评分数据');
    }
    detail.playerName = info.name ?? '';
    detail.alias = info.alias ?? '';
    detail.number = info.number ?? '';
    detail.position = info.position ?? '';
    detail.photo = info.photo ?? info.logoUrl ?? '';
    detail.mins = info.mins ?? '';
    detail.pts = info.pts ?? 0;
    detail.reb = info.reb ?? 0;
    detail.asts = info.asts ?? 0;
    detail.stl = info.stl ?? 0;
    detail.blk = info.blk ?? 0;
    detail.twoPoints = info.twoPoints ?? '';
    detail.threePoints = info.threePoints ?? '';
    detail.ft = info.ft ?? '';
    detail.fgp = info.fgp ?? '';
    detail.tpp = info.tpp ?? '';
    detail.plusMinus = info.plusMinus ?? '';
    detail.scoreAvg = info.userScoreAvg ?? 0;
    detail.scoreCount = info.userScoreCount ?? 0;
    // 评分分布：{ "2":n, "4":n, "6":n, "8":n, "10":n }
    const dist = resp.props?.pageProps?.scoreInfo?.scoreDistribution;
    const buckets: ScoreBucket[] = [];
    if (dist) {
      for (const key of ['2', '4', '6', '8', '10']) {
        const b: ScoreBucket = new ScoreBucket();
        b.score = Number.parseInt(key);
        b.count = dist[key] ?? 0;
        buckets.push(b);
      }
    }
    detail.buckets = buckets;
    // 亮回复：SSR hotComment 三态（数组/单条对象/字符串），防御性解析
    try {
      const hc = resp.props?.pageProps?.scoreInfo?.hotComment;
      const list: PlayerScoreComment[] = [];
      if (typeof hc === 'string') {
        if (hc.length > 0) {
          const c: PlayerScoreComment = new PlayerScoreComment();
          c.content = hc;
          list.push(c);
        }
      } else if (Array.isArray(hc)) {
        for (const it of hc) {
          if (it && (it.content ?? it.commentContent ?? '').length > 0) {
            list.push(NbaApi.mapHotComment(it));
          }
        }
      } else if (hc) {
        if ((hc.content ?? hc.commentContent ?? '').length > 0) {
          list.push(NbaApi.mapHotComment(hc));
        }
      }
      detail.comments = list;
    } catch (e) {
      detail.comments = [];
    }
    return detail;
  }

  /** 按 matchId 查询当前比赛快照（用于进行中比赛轮询刷新比分 / 节次状态） */
  static async getMatchSnapshot(matchId: string, league: string = 'nba'): Promise<MatchItem | null> {
    const days: MatchDay[] = league === 'cba' ? await NbaApi.getCbaSchedule() : await NbaApi.getSchedule();
    for (const day of days) {
      for (const m of day.matches) {
        if (m.matchId === matchId) {
          return m;
        }
      }
    }
    return null;
  }

  private static matchScoresMem: Map<string, PlayerScoreRow[]> = new Map();
  private static matchScoresMemTs: Map<string, number> = new Map();
  private static matchScoresInflight: Map<string, Promise<PlayerScoreRow[]>> = new Map();
  /** 名单短缓存时长（毫秒）：比分页 15s 轮询显式 forceRefresh，正常点入详情可直接命中 */
  private static readonly MATCH_SCORES_TTL_MS: number = 8000;

  /** 比赛球员评分（8s 短缓存 + 在途请求合并；forceRefresh=true 强制拉新用于比分页轮询） */
  static getMatchScores(matchId: string, teamId: string, forceRefresh: boolean = false): Promise<PlayerScoreRow[]> {
    const key: string = `${matchId}_${teamId}`;
    if (!forceRefresh) {
      const ts: number = NbaApi.matchScoresMemTs.get(key) ?? 0;
      const hit: PlayerScoreRow[] | undefined = NbaApi.matchScoresMem.get(key);
      if (hit && Date.now() - ts < NbaApi.MATCH_SCORES_TTL_MS) {
        return Promise.resolve(hit);
      }
      const inflight: Promise<PlayerScoreRow[]> | undefined = NbaApi.matchScoresInflight.get(key);
      if (inflight) {
        return inflight;
      }
    }
    const task: Promise<PlayerScoreRow[]> = NbaApi.fetchMatchScores(matchId, teamId)
      .then((rows: PlayerScoreRow[]): PlayerScoreRow[] => {
        if (rows.length > 0) {
          NbaApi.capMemMap(NbaApi.matchScoresMem, 80);
          NbaApi.matchScoresMem.set(key, rows);
          NbaApi.matchScoresMemTs.set(key, Date.now());
        }
        NbaApi.matchScoresInflight.delete(key);
        return rows;
      })
      .catch((e: Error): PlayerScoreRow[] => {
        NbaApi.matchScoresInflight.delete(key);
        throw e;
      });
    NbaApi.matchScoresInflight.set(key, task);
    return task;
  }

  /** 比赛球员评分（原网络实现，返回按评分降序） */
  /** 内存缓存 Map 容量上限（FIFO 淘汰最早写入项） */
  private static capMemMap<V>(m: Map<string, V>, maxSize: number): void {
    while (m.size >= maxSize) {
      let first: string | null = null;
      let hasAny: boolean = false;
      for (const k of m.keys()) {
        first = k;
        hasAny = true;
        break;
      }
      if (!hasAny || first === null) {
        break;
      }
      m.delete(first);
      NbaApi.matchScoresMemTs.delete(first);
    }
  }

  private static async fetchMatchScores(matchId: string, teamId: string): Promise<PlayerScoreRow[]> {
    const url: string =
      `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/teamMatchRosterScoreStats?matchId=${matchId}&teamId=${teamId}&userId=`;
    const resp = await HttpManager.getJson<ScoreApiRespDto>(url);
    const players = resp.result?.players;
    const result: PlayerScoreRow[] = [];
    if (!players) {
      return result;
    }
    for (const p of players) {
      const s = p.stats;
      if (!s) {
        continue;
      }
      const row: PlayerScoreRow = new PlayerScoreRow();
      row.playerId = s.playerId ?? p.playerOrStaffId ?? '';
      row.teamId = s.teamId ?? teamId;
      row.name = s.name ?? '';
      row.alias = s.alias ?? '';
      row.number = s.number ?? '';
      row.position = s.position ?? '';
      row.photo = s.photo ?? s.logoUrl ?? '';
      row.mins = s.mins ?? '';
      row.pts = s.pts ?? 0;
      row.reb = s.reb ?? 0;
      row.ast = s.asts ?? 0;
      row.stl = s.stl ?? 0;
      row.blk = s.blk ?? 0;
      row.fgp = s.fgp ?? '';
      row.starter = s.starter === 1;
      row.scoreAvg = s.userScoreAvg ?? 0;
      row.scoreCount = s.userScoreCount ?? 0;
      row.comment = p.comment?.commentContent ?? p.comment?.content ?? '';
      // 评分分布（官方 App 数据源，SSR 空化时由本接口补齐详情页）
      const dist = s.scoreDistribution;
      if (dist) {
        for (const key of ['2', '4', '6', '8', '10']) {
          const b: ScoreBucket = new ScoreBucket();
          b.score = Number.parseInt(key);
          b.count = dist[key] ?? 0;
          row.scoreDistribution.push(b);
        }
      }
      row.commentUser = p.comment?.userName ?? p.comment?.nickName ?? p.comment?.nickname ?? '';
      row.commentStar = p.comment?.starLevel ?? p.comment?.userStar ?? 0;
      row.commentTime = p.comment?.createTime ?? p.comment?.timeStr ?? '';
      row.commentLocation = p.comment?.location ?? p.comment?.province ?? '';
      row.commentLights = p.comment?.lightNum ?? p.comment?.lightCount ?? 0;
      result.push(row);
    }
    result.sort((a: PlayerScoreRow, b: PlayerScoreRow): number => b.scoreAvg - a.scoreAvg);
    return result;
  }

  /* ================= 官方新评分体系 bplcommentapi ================= */

  private static readonly BPL_API: string = 'https://games.mobileapi.hupu.com/1/8.0.99/bplcommentapi';
  /** matchId → 该场全部球员的 basketball_item 摘要缓存（整场球员共享，切换球员零定位开销） */
  private static matchSubjectsCache: Map<string, PlayerScoreSubject[]> = new Map();
  /** matchId → basketball_match 节点的 nodeId 缓存 */
  private static matchNodeIdCache: Map<string, number> = new Map();

  private static ijFirst(info: Record<string, Object> | null | undefined, key: string): string {
    if (info === undefined || info === null) {
      return '';
    }
    const v: Object = info[key];
    if (v === undefined || v === null) {
      return '';
    }
    if (Array.isArray(v)) {
      const arr: Object[] = v as Object[];
      if (arr.length === 0 || arr[0] === undefined || arr[0] === null) {
        return '';
      }
      const f: Object = arr[0];
      return (typeof f === 'string' || typeof f === 'number') ? `${f}` : '';
    }
    if (typeof v === 'string' || typeof v === 'number') {
      return `${v}`;
    }
    return '';
  }

  private static colorHexNorm(v: string): string {
    if (v.length === 0) {
      return '';
    }
    const s: string = v.trim();
    if (s.startsWith('#')) {
      return s.length === 7 ? s : '';
    }
    return s.length === 6 ? `#${s}` : '';
  }

  private static parseTs(v: string): number {
    const n: number = Number.parseFloat(v);
    if (Number.isNaN(n) || n <= 0) {
      return 0;
    }
    return n < 1e12 ? Math.round(n * 1000) : Math.round(n);
  }

  private static bucketsFromMap(dist: Record<string, number> | null | undefined, count: number): ScoreBucket[] {
    const out: ScoreBucket[] = [];
    let sum: number = 0;
    for (const key of ['2', '4', '6', '8', '10']) {
      const b: ScoreBucket = new ScoreBucket();
      b.score = Number.parseInt(key);
      b.count = dist ? (dist[key] ?? 0) : 0;
      if (b.count < 0) {
        b.count = 0;
      }
      sum += b.count;
      out.push(b);
    }
    return sum > 0 ? out : [];
  }

  private static toScoreSubject(nd: BplScoreInfoDto): PlayerScoreSubject | null {
    if (!nd) {
      return null;
    }
    const ij: Record<string, Object> | null | undefined = nd.infoJson;
    const itemNo: string = nd.bizId !== undefined && nd.bizId !== null ? `${nd.bizId}` : '';
    const playerId: string = NbaApi.ijFirst(ij, 'itemId');
    if (itemNo.length === 0 || playerId.length === 0) {
      return null;
    }
    const s: PlayerScoreSubject = new PlayerScoreSubject();
    s.playerId = playerId;
    s.itemNo = itemNo;
    s.name = nd.name ?? '';
    s.scoreAvg = nd.scoreAvg ?? 0;
    s.buckets = NbaApi.bucketsFromMap(nd.scoreDistribution, nd.scorePersonCount ?? 0);
    let bSum: number = 0;
    for (const b of s.buckets) {
      bSum += b.count;
    }
    s.scorePersonCount = (nd.scorePersonCount ?? 0) > 0 ? (nd.scorePersonCount ?? 0) : bSum;
    s.bgColor = NbaApi.colorHexNorm(nd.bgColor ?? '') || NbaApi.colorHexNorm(NbaApi.ijFirst(ij, 'itemBgColor'));
    s.teamLogo = NbaApi.ijFirst(ij, 'teamLogo');
    if (nd.image && nd.image.length > 0) {
      s.photo = nd.image[0] ?? '';
    }
    s.mins = NbaApi.ijFirst(ij, 'minutes');
    s.pts = NbaApi.ijFirst(ij, 'pts');
    s.reb = NbaApi.ijFirst(ij, 'reb');
    s.asts = NbaApi.ijFirst(ij, 'ast') || NbaApi.ijFirst(ij, 'asts');
    s.stl = NbaApi.ijFirst(ij, 'stl');
    s.blk = NbaApi.ijFirst(ij, 'blk');
    s.plusMinus = NbaApi.ijFirst(ij, 'plusMinus');
    s.desc = NbaApi.ijFirst(ij, 'desc');
    return s;
  }

  private static collectItemNodes(wraps: BplNodeWrapDto[], into: PlayerScoreSubject[]): void {
    for (const w of wraps) {
      const nd: BplScoreInfoDto | null | undefined = w.node;
      if (nd && (nd.bizType ?? '') === 'basketball_item') {
        const s: PlayerScoreSubject | null = NbaApi.toScoreSubject(nd);
        if (s !== null) {
          into.push(s);
        }
      } else if (w.subNodes && w.subNodes.length > 0) {
        NbaApi.collectItemNodes(w.subNodes, into);
      }
    }
  }

  private static async probeBm(bn: number): Promise<BmProbe | null> {
    if (bn < 1) {
      return null;
    }
    const url: string = `${NbaApi.BPL_API}/bpl/score_tree/getSelfByBizKey?outBizType=basketball_match&outBizNo=${bn}`;
    try {
      const resp: BplTreeRespDto = await HttpManager.getJson<BplTreeRespDto>(url);
      const data = resp.data;
      if (!data || !data.detail) {
        return null;
      }
      const ij: Record<string, Object> | null | undefined = data.detail.infoJson;
      const mid: string = NbaApi.ijFirst(ij, 'matchId');
      const mt: number = NbaApi.parseTs(NbaApi.ijFirst(ij, 'matchTime'));
      if (mid.length === 0 || mt <= 0 || !data.nodeId) {
        return null;
      }
      const p: BmProbe = new BmProbe();
      p.bn = bn;
      p.nodeId = data.nodeId;
      p.matchId = mid;
      p.matchTime = mt;
      p.info = ij ?? null;
      return p;
    } catch (e) {
      return null;
    }
  }

  /** 在目标附近探测最近的有效比赛节点（应对 bizId 非连续空号） */
  private static async probeNear(bn: number, spread: number): Promise<BmProbe | null> {
    const direct: BmProbe | null = await NbaApi.probeBm(bn);
    if (direct !== null) {
      return direct;
    }
    const nums: number[] = [];
    for (let d = 1; d <= spread; d++) {
      nums.push(bn - d);
      nums.push(bn + d);
    }
    const res: (BmProbe | null)[] = await Promise.all(nums.map((n: number) => NbaApi.probeBm(n)));
    let best: BmProbe | null = null;
    let bestDist: number = 999999;
    for (const r of res) {
      if (r !== null) {
        const dist: number = Math.abs(r.bn - bn);
        if (dist < bestDist) {
          bestDist = dist;
          best = r;
        }
      }
    }
    return best;
  }

  /** 会话级比赛 outBizNo 锚点（bn + matchTime），跨比赛复用估算基准 */
  private static anchorBn: number = 9000;
  private static anchorTime: number = 1794268800000;

  /** 分批并发扫描窗口（每批 12 个并发，按离中心距离由近到远，找到 matchId 立即停止） */
  private static async scanWindow(center: number, radius: number, matchId: string,
    targetTime: number, probed: Set<number>): Promise<BmProbe | null> {
    const slope: number = 9.5 / 86400000;
    let curCenter: number = center;
    // 最多分两轮：第一轮中心附近 radius 的一半，若未命中根据已探到的点修正中心后再扫剩余范围
    for (let pass = 0; pass < 2; pass++) {
      const seq: number[] = [];
      for (let d = 0; d <= radius; d++) {
        if (d === 0) {
          seq.push(curCenter);
        } else {
          seq.push(curCenter - d);
          seq.push(curCenter + d);
        }
      }
      const todo: number[] = [];
      for (const n of seq) {
        if (n >= 1 && !probed.has(n)) {
          todo.push(n);
        }
      }
      // 第一轮只扫一半预算（约 radius 内密集区），第二轮扫剩余全部
      const budget: number = pass === 0 ? Math.min(todo.length, Math.ceil(radius * 1.4)) : todo.length;
      const count: number = Math.min(budget, todo.length);
      let anchorCandidate: BmProbe | null = null;
      for (let i = 0; i < count; i += 12) {
        const slice: number[] = todo.slice(i, i + 12);
        for (const n of slice) {
          probed.add(n);
        }
        const rs: (BmProbe | null)[] = await Promise.all(slice.map((n: number) => NbaApi.probeBm(n)));
        for (const r of rs) {
          if (r !== null) {
            if (r.matchId === matchId) {
              return r;
            }
            if (anchorCandidate === null || Math.abs(r.matchTime - targetTime) < Math.abs(anchorCandidate.matchTime - targetTime)) {
              anchorCandidate = r;
            }
          }
        }
        // 若本批已找到离目标时间极近的点且还没命中，说明中心偏差已小，继续按序扫即可
      }
      if (anchorCandidate !== null) {
        // 用离目标最近的已探点重新计算中心，进入第二轮扫剩余范围
        curCenter = Math.round(anchorCandidate.bn + (targetTime - anchorCandidate.matchTime) * slope);
      }
    }
    return null;
  }

  private static matchSubjectsInflight: Map<string, Promise<PlayerScoreSubject[]>> = new Map();
  private static diskSubjectsChecked: Set<string> = new Set();
  private static anchorLoadedFromDisk: boolean = false;
  private static lastAnchorSavedAt: number = 0;

  private static subjCacheKey(matchId: string, league: string): string {
    const lg: string = league.toUpperCase() === 'CBA' ? 'CBA' : 'NBA';
    return `pscore_subj_v2_${lg}_${matchId}`;
  }

  private static mnodeCacheKey(matchId: string): string {
    return `bpl_mnode/${matchId}`;
  }

  private static validSubjects(arr: PlayerScoreSubject[]): boolean {
    if (!Array.isArray(arr) || arr.length === 0) {
      return false;
    }
    for (const s of arr) {
      if (s && s.itemNo && s.itemNo.length > 0) {
        if (!s.buckets) {
          s.buckets = [];
        }
        return true;
      }
    }
    return false;
  }

  /** 同步读取内存中的评分主体缓存（命中时首帧即可拿到 itemNo 并发拉评论） */
  static peekMatchScoreSubjects(matchId: string): PlayerScoreSubject[] | undefined {
    return NbaApi.matchSubjectsCache.get(matchId);
  }

  private static saveCacheQuiet(ctx: common.Context | undefined, key: string, json: string): void {
    if (!ctx) {
      return;
    }
    CacheStore.put(ctx, key, json).catch(() => {});
  }

  /** 从磁盘恢复上次定位过的会话锚点（避免冷启动从默认锚点跨几百场扫描） */
  private static async ensureAnchorLoaded(ctx: common.Context | undefined): Promise<void> {
    if (NbaApi.anchorLoadedFromDisk || !ctx) {
      return;
    }
    NbaApi.anchorLoadedFromDisk = true;
    try {
      const c: CachedPayload | null = await CacheStore.get(ctx, 'bpl_anchor');
      if (c) {
        const obj = JSON.parse(c.json) as Record<string, number>;
        const bn: number = obj['bn'] ?? 0;
        const t: number = obj['time'] ?? 0;
        // 磁盘锚点比默认 2026-11 锚点更新时优先采用
        if (bn > 0 && t > NbaApi.anchorTime) {
          NbaApi.anchorBn = bn;
          NbaApi.anchorTime = t;
        }
      }
    } catch (e) {
    }
  }

  private static saveAnchorQuiet(ctx: common.Context | undefined): void {
    if (!ctx || Date.now() - NbaApi.lastAnchorSavedAt < 60000) {
      return;
    }
    NbaApi.lastAnchorSavedAt = Date.now();
    const obj: Record<string, number> = { 'bn': NbaApi.anchorBn, 'time': NbaApi.anchorTime };
    NbaApi.saveCacheQuiet(ctx, 'bpl_anchor', JSON.stringify(obj));
  }

  private static async readNodeId(matchId: string, ctx: common.Context | undefined): Promise<number> {
    const memId: number | undefined = NbaApi.matchNodeIdCache.get(matchId);
    if (memId !== undefined && memId > 0) {
      return memId;
    }
    if (ctx) {
      try {
        const c: CachedPayload | null = await CacheStore.get(ctx, NbaApi.mnodeCacheKey(matchId));
        if (c) {
          const id: number = Number.parseInt(c.json);
          if (!Number.isNaN(id) && id > 0) {
            NbaApi.matchNodeIdCache.set(matchId, id);
            return id;
          }
        }
      } catch (e) {
      }
    }
    return 0;
  }

  private static async getMatchBeginTime(matchId: string, lg: string): Promise<number> {
    try {
      const miUrl: string = `https://games.mobileapi.hupu.com/1/7.5.29/basketballapi/matchInfo?matchId=${matchId}&leagueType=${lg}`;
      const mi: MatchInfoLiteRespDto = await HttpManager.getJson<MatchInfoLiteRespDto>(miUrl);
      const bt: number = mi.result?.beginTime ?? 0;
      if (bt > 0) {
        return bt < 1e12 ? Math.round(bt * 1000) : Math.round(bt);
      }
    } catch (e) {
    }
    return 0;
  }

  /** 拉取比赛节点下全部球员评分条目并填充比赛级信息 */
  private static async fetchSubjectsByNodeId(mNodeId: number, mInfo: Record<string, Object> | null): Promise<PlayerScoreSubject[]> {
    const out: PlayerScoreSubject[] = [];
    let page: number = 1;
    let total: number = 0;
    const seenItem: Set<string> = new Set();
    while (page <= 4) {
      const u: string =
        `https://games.mobileapi.hupu.com/1/8.0.99/bplcommentapi/bff/bpl/score_tree/groupAndSubNodes` +
          `?nodeId=${mNodeId}&page=${page}&pageSize=100`;
      const resp: BplGroupRespDto = await HttpManager.getJson<BplGroupRespDto>(u);
      const npr = resp.data?.nodePageResult;
      if (!npr) {
        break;
      }
      total = npr.totalCount ?? 0;
      const rawList = npr.data ?? [];
      if (rawList.length === 0) {
        break;
      }
      const pageItems: PlayerScoreSubject[] = [];
      NbaApi.collectItemNodes(rawList, pageItems);
      for (const it of pageItems) {
        if (!seenItem.has(it.itemNo)) {
          seenItem.add(it.itemNo);
          out.push(it);
        }
      }
      if (out.length >= total) {
        break;
      }
      page++;
    }

    if (out.length > 0 && mInfo !== null) {
      const homeName: string = NbaApi.ijFirst(mInfo, 'homeTeamName');
      const awayName: string = NbaApi.ijFirst(mInfo, 'awayTeamName');
      const homeScore: string = NbaApi.ijFirst(mInfo, 'homeTeamScore');
      const awayScore: string = NbaApi.ijFirst(mInfo, 'awayTeamScore');
      const homeLogo: string = NbaApi.ijFirst(mInfo, 'homeTeamLogo');
      const awayLogo: string = NbaApi.ijFirst(mInfo, 'awayTeamLogo');
      let dateText: string = NbaApi.ijFirst(mInfo, 'desc');
      if (dateText.startsWith('比赛日期：')) {
        dateText = dateText.substring(5);
      }
      for (const s of out) {
        s.homeTeamName = homeName;
        s.awayTeamName = awayName;
        s.homeScore = homeScore;
        s.awayScore = awayScore;
        s.homeLogo = homeLogo;
        s.awayLogo = awayLogo;
        s.matchDateText = dateText;
      }
    }
    return out;
  }

  /** 网络解析评分主体：已知 nodeId 直达（1~2 个请求），未知才走锚点探测 */
  private static async resolveSubjectsNetwork(matchId: string, league: string, ctx: common.Context | undefined): Promise<PlayerScoreSubject[]> {
    const tStart: number = Date.now();
    const lg: string = league.toUpperCase() === 'CBA' ? 'CBA' : 'NBA';
    await NbaApi.ensureAnchorLoaded(ctx);

    // 路径 A：已有缓存的 nodeId → 直接拉球员主体，彻底跳过 bn 扫描（仅在缺失比赛级队徽比分时并发补 matchInfo）
    const knownNodeId: number = await NbaApi.readNodeId(matchId, ctx);
    if (knownNodeId > 0) {
      // 球员条目 infoJson 自带 bgColor/teamLogo/photo/desc/七项数据，无需再请求 matchInfo；
      // 比赛比分与对阵队徽由调用方 param 提供或在合并时补缺。
      const out: PlayerScoreSubject[] = await NbaApi.fetchSubjectsByNodeId(knownNodeId, null)
        .catch((): PlayerScoreSubject[] => []);
      if (NbaApi.validSubjects(out)) {
        NbaApi.capMemMap(NbaApi.matchSubjectsCache, 48);
        NbaApi.matchSubjectsCache.set(matchId, out);
        NbaApi.saveCacheQuiet(ctx, NbaApi.subjCacheKey(matchId, lg), JSON.stringify(out));
        hilog.info(0x0000, 'ScoreSubj', 'direct nodeId hit matchId=%{public}s ms=%{public}d', matchId, Date.now() - tStart);
        return out;
      }
      // 缓存的 nodeId 失效则回退探测
      NbaApi.matchNodeIdCache.delete(matchId);
    }

    // 路径 B：锚点探测比赛 bn
    const targetTimeFromNet: number = await NbaApi.getMatchBeginTime(matchId, lg);
    const targetTime: number = targetTimeFromNet > 0 ? targetTimeFromNet : Date.now();
    let pMatch: BmProbe | null = null;
    const probed: Set<number> = new Set();
    const slope: number = 9.5 / 86400000;
    let est: number = Math.round(NbaApi.anchorBn + (targetTime - NbaApi.anchorTime) * slope);

    for (let it = 0; it < 3; it++) {
      const r: BmProbe | null = await NbaApi.probeNear(Math.max(1, est), 3);
      if (r !== null) {
        probed.add(r.bn);
        if (r.matchId === matchId) {
          pMatch = r;
          break;
        }
        // 每次拿到新探测点立刻同步会话锚点，后续比赛定位越走越准
        NbaApi.anchorBn = r.bn;
        NbaApi.anchorTime = r.matchTime;
        est = Math.round(r.bn + (targetTime - r.matchTime) * slope);
        if (Math.abs(est - r.bn) <= 4) {
          break;
        }
      } else {
        est = est + 6;
      }
    }

    if (pMatch === null) {
      pMatch = await NbaApi.scanWindow(est, 45, matchId, targetTime, probed);
      if (pMatch === null) {
        pMatch = await NbaApi.scanWindow(est, 160, matchId, targetTime, probed);
      }
    }
    if (pMatch !== null) {
      NbaApi.anchorBn = pMatch.bn;
      NbaApi.anchorTime = pMatch.matchTime;
      NbaApi.saveAnchorQuiet(ctx);
    }

    hilog.info(0x0000, 'ScoreSubj', 'locate matchId=%{public}s found=%{public}s ms=%{public}d', matchId, `${pMatch !== null}`, Date.now() - tStart);
    if (pMatch === null || pMatch.nodeId <= 0) {
      return [];
    }

    const mNodeId: number = pMatch.nodeId;
    NbaApi.matchNodeIdCache.set(matchId, mNodeId);
    NbaApi.saveCacheQuiet(ctx, NbaApi.mnodeCacheKey(matchId), `${mNodeId}`);

    const out: PlayerScoreSubject[] = await NbaApi.fetchSubjectsByNodeId(mNodeId, pMatch.info);
    if (NbaApi.validSubjects(out)) {
      NbaApi.capMemMap(NbaApi.matchSubjectsCache, 48);
      NbaApi.matchSubjectsCache.set(matchId, out);
      NbaApi.saveCacheQuiet(ctx, NbaApi.subjCacheKey(matchId, lg), JSON.stringify(out));
    }
    return out;
  }

  /**
   * 解析一场比赛的全部球员官方评分主体（basketball_item）。
   * 三级加速：内存缓存（0ms）→ 磁盘 Preferences 缓存（毫秒级）→ 网络（nodeId 直达 / 锚点探测，带在途请求合并）。
   */
  static async getMatchScoreSubjects(matchId: string, league: string, ctx?: common.Context): Promise<PlayerScoreSubject[]> {
    const mem: PlayerScoreSubject[] | undefined = NbaApi.matchSubjectsCache.get(matchId);
    if (mem && NbaApi.validSubjects(mem)) {
      return mem;
    }
    // 会话内同一比赛只查一次磁盘缓存；首次未命中再走网络
    if (ctx && !NbaApi.diskSubjectsChecked.has(matchId)) {
      try {
        const c: CachedPayload | null = await CacheStore.get(ctx, NbaApi.subjCacheKey(matchId, league));
        if (c) {
          const arr = JSON.parse(c.json) as PlayerScoreSubject[];
          if (NbaApi.validSubjects(arr)) {
            if (NbaApi.diskSubjectsChecked.size > 200) { NbaApi.diskSubjectsChecked.clear(); }
            NbaApi.diskSubjectsChecked.add(matchId);
            NbaApi.capMemMap(NbaApi.matchSubjectsCache, 48);
            NbaApi.matchSubjectsCache.set(matchId, arr);
            return arr;
          }
        }
      } catch (e) {
      }
      if (NbaApi.diskSubjectsChecked.size > 200) { NbaApi.diskSubjectsChecked.clear(); }
      NbaApi.diskSubjectsChecked.add(matchId);
    }
    const inflight: Promise<PlayerScoreSubject[]> | undefined = NbaApi.matchSubjectsInflight.get(matchId);
    if (inflight) {
      return inflight;
    }
    const task: Promise<PlayerScoreSubject[]> = NbaApi.resolveSubjectsNetwork(matchId, league, ctx)
      .then((out: PlayerScoreSubject[]): PlayerScoreSubject[] => {
        NbaApi.matchSubjectsInflight.delete(matchId);
        return out;
      })
      .catch((e: Error): PlayerScoreSubject[] => {
        NbaApi.matchSubjectsInflight.delete(matchId);
        throw e;
      });
    NbaApi.matchSubjectsInflight.set(matchId, task);
    return task;
  }

  /** 从外部写入已定位的 matchId → nodeId 映射（配合本地持久化缓存） */
  static setMatchNodeIdCache(matchId: string, nodeId: number): void {
    if (matchId.length > 0 && nodeId > 0) {
      NbaApi.matchNodeIdCache.set(matchId, nodeId);
    }
  }

  private static relativeTime(publishMs: number, fallback: string): string {
    if (publishMs <= 0) {
      return fallback;
    }
    const diff: number = Math.floor((Date.now() - publishMs) / 1000);
    if (diff < 60) {
      return '刚刚';
    }
    if (diff < 3600) {
      return `${Math.max(1, Math.floor(diff / 60))}分钟前`;
    }
    if (diff < 86400) {
      return `${Math.floor(diff / 3600)}小时前`;
    }
    if (diff < 7 * 86400) {
      return `${Math.floor(diff / 86400)}天前`;
    }
    if (fallback.length === 10 && fallback.indexOf('-') === 4) {
      const nowY: string = `${new Date().getFullYear()}-`;
      if (fallback.startsWith(nowY)) {
        return fallback.substring(5);
      }
    }
    return fallback;
  }

  private static mapBplComment(c: BplCommentDto, depth: number = 0): PlayerScoreComment {
    const m: PlayerScoreComment = new PlayerScoreComment();
    m.commentId = c.commentId !== undefined && c.commentId !== null ? `${c.commentId}` : '';
    m.userId = c.commentUserId !== undefined && c.commentUserId !== null ? `${c.commentUserId}` : '';
    m.userName = c.commentUserName ?? '';
    m.avatar = c.commentUserHeadImg ?? '';
    m.content = c.commentContent ?? '';
    const pm: number = c.publishTime ?? 0;
    m.publishTimeMs = pm;
    m.timeText = NbaApi.relativeTime(pm, c.commentDate ?? '');
    m.location = c.ipLocation ?? '';
    m.lightCount = c.lightCount ?? 0;
    m.score = c.score ?? 0;
    if (c.parentCommentUserName && (c.parentCommentUserName.length > 0)) {
      if (c.parentCommentCanSee !== false) {
        m.replyToUser = c.parentCommentUserName;
        m.replyToContent = c.parentCommentContent ?? '';
      }
    }
    const imgs = c.commentContentImages ?? [];
    for (const im of imgs) {
      const u: string = im.commentContent ?? '';
      if (u.startsWith('http')) {
        m.images.push(u);
      }
    }
    if (depth === 0) {
      const subs = c.subCommentList ?? [];
      for (const sc of subs) {
        const sm: PlayerScoreComment = NbaApi.mapBplComment(sc, 1);
        m.subComments.push(sm);
      }
    }
    m.subCommentCount = c.subCommentCount ?? m.subComments.length;
    if (m.subCommentCount < m.subComments.length) {
      m.subCommentCount = m.subComments.length;
    }
    m.subHasMore = m.subCommentCount > m.subComments.length;
    return m;
  }

  /** 亮回复列表（官方最热亮评，未登录可拉取，含楼中楼预览） */
  static async getPlayerHotComments(itemNo: string, outBizType: string = 'basketball_item'): Promise<PlayerScoreComment[]> {
    const url: string = `${NbaApi.BPL_API}/bpl/comment/list/primarySingleRow/hottest?outBizType=${outBizType}&outBizNo=${itemNo}`;
    const resp: BplHotRespDto = await HttpManager.getJson<BplHotRespDto>(url);
    const list = resp.data ?? [];
    const out: PlayerScoreComment[] = [];
    for (const c of list) {
      const m: PlayerScoreComment = NbaApi.mapBplComment(c);
      if (m.content.length > 0 || m.images.length > 0) {
        out.push(m);
      }
    }
    // 按点亮数从高到低排序展示（最亮语义）
    out.sort((a: PlayerScoreComment, b: PlayerScoreComment): number => b.lightCount - a.lightCount);
    return out;
  }

  /**
   * 评论流（官方分页接口）。
   * order：""=最亮（返回热评） / "latest"=最晚（desc） / "early"=最早（asc）
   */
  static async getPlayerComments(itemNo: string, order: string, cursor: string,
    outBizType: string = 'basketball_item'): Promise<PlayerCommentPage> {
    if (order === '') {
      const page: PlayerCommentPage = new PlayerCommentPage();
      page.list = await NbaApi.getPlayerHotComments(itemNo, outBizType);
      page.commentCount = page.list.length;
      page.hasMore = false;
      page.cursor = '';
      return page;
    }
    const bplOrder: string = order === 'early' ? 'asc' : 'desc';
    const publishTime: string = cursor.length > 0 ? cursor :
      (order === 'early' ? '31507200000' : `${Date.now()}`);
    const url: string =
      `${NbaApi.BPL_API}/bpl/comment/list/primarySingleRow?outBizType=${outBizType}&outBizNo=${itemNo}` +
        `&order=${bplOrder}&publishTime=${encodeURIComponent(publishTime)}`;
    const resp: BplCommentRespDto = await HttpManager.getJson<BplCommentRespDto>(url);
    const data = resp.data;
    const page: PlayerCommentPage = new PlayerCommentPage();
    if (!data) {
      page.hasMore = false;
      return page;
    }
    page.commentCount = data.commentCount ?? 0;
    const list = data.comments ?? [];
    for (const c of list) {
      const m: PlayerScoreComment = NbaApi.mapBplComment(c);
      if (m.content.length > 0 || m.images.length > 0) {
        page.list.push(m);
      }
    }
    const pt: number = data.cursor?.publishTime ?? 0;
    page.cursor = pt > 0 ? `${pt}` : '';
    page.hasMore = (data.hasMore ?? false) && page.list.length > 0 && page.cursor.length > 0;
    return page;
  }

  /** 楼中楼回复加载（cursor 为空时传当前时间戳可一次拉全部子回复） */
  static async getSubComments(itemNo: string, parentCommentId: string, cursor: string,
    outBizType: string = 'basketball_item'): Promise<PlayerCommentPage> {
    const publishTime: string = cursor.length > 0 ? cursor : `${Date.now()}`;
    const url: string =
      `${NbaApi.BPL_API}/bpl/comment/list/primarySingleRow/subCommentList?outBizType=${outBizType}&outBizNo=${itemNo}` +
        `&parentCommentId=${encodeURIComponent(parentCommentId)}&pageSize=30&queryType=brightest` +
        `&publishTime=${encodeURIComponent(publishTime)}`;
    const resp: BplCommentRespDto = await HttpManager.getJson<BplCommentRespDto>(url);
    const data = resp.data;
    const page: PlayerCommentPage = new PlayerCommentPage();
    if (!data) {
      return page;
    }
    const list = data.comments ?? [];
    for (const c of list) {
      const m: PlayerScoreComment = NbaApi.mapBplComment(c, 1);
      m.subComments = [];
      page.list.push(m);
    }
    const pt: number = data.cursor?.publishTime ?? 0;
    page.cursor = pt > 0 ? `${pt}` : '';
    page.hasMore = (data.hasMore ?? false) && list.length > 0;
    page.commentCount = data.commentCount ?? list.length;
    return page;
  }

  private static mapMatch(m: NbaMatchDto): MatchItem {
    const item: MatchItem = new MatchItem();
    item.matchId = m.matchId ?? '';
    item.status = m.matchStatus ?? '';
    item.statusCn = m.matchStatusChinese ?? '';
    item.statusDesc = m.frontEndMatchStatus?.desc ?? '';
    item.homeName = m.homeTeamName ?? '';
    item.awayName = m.awayTeamName ?? '';
    item.homeTeamId = m.homeTeamId ?? '';
    item.awayTeamId = m.awayTeamId ?? '';
    item.homeLogo = m.homeTeamLogo ?? '';
    item.awayLogo = m.awayTeamLogo ?? '';
    item.homeScore = m.homeScore === null || m.homeScore === undefined ? '' : `${m.homeScore}`;
    item.awayScore = m.awayScore === null || m.awayScore === undefined ? '' : `${m.awayScore}`;
    item.matchTime = m.matchTime ?? '';
    item.stage = m.competitionStageDesc ?? '';
    item.scorePv = m.score ?? '';
    return item;
  }

  private static extractNextData(html: string): string {
    const marker: string = '__NEXT_DATA__';
    const i: number = html.indexOf(marker);
    if (i < 0) {
      throw new Error('页面结构已变化');
    }
    const s: number = html.indexOf('>', i) + 1;
    const e: number = html.indexOf('</script>', s);
    if (s <= 0 || e <= s) {
      throw new Error('页面数据解析失败');
    }
    return html.substring(s, e);
  }
}
