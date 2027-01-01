import { HttpManager } from './HttpManager';
import { htmlToText } from '../common/Utils';
import { PlayerScoreRow, PlayerScoreSubject, ScoreBucket } from '../model/Models';

/* ==================== 数据模型 ==================== */

/** 英雄联盟官方资讯条目（newsList tagCode=lol，与官方英雄联盟频道资讯流完全一致） */
export class LolNewsItem {
  nid: string = '';
  tid: string = '';
  title: string = '';
  img: string = '';
  replies: number = 0;
  lights: number = 0;
  publishTime: string = '';
  isVideo: boolean = false;
}

export class LolNewsPage {
  items: LolNewsItem[] = [];
  /** 下一页游标（最后一条的 nid，注意不是 tid） */
  cursor: string = '';
  hasMore: boolean = false;
}

/** 电竞赛程单场比赛 */
export class LolScheduleMatch {
  matchId: string = '';
  businessType: string = '';
  subMatchBusinessType: string = '';
  matchStatus: string = '';
  matchStatusDesc: string = '';
  matchStartTimeStamp: string = '';
  matchStartDate: string = '';
  /** 完整阶段名（如 LCC单循环积分赛） */
  matchIntroduction: string = '';
  /** 阶段短名（如 单循环积分赛） */
  matchName: string = '';
  scoreCountText: string = '';
  homeName: string = '';
  awayName: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  homeTeamId: string = '';
  awayTeamId: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  /** 开赛时间 HH:mm */
  timeText: string = '';
  liveRoomLink: string = '';
}

export class LolScheduleDay {
  dayTime: string = '';
  /** 日期分组标题（接口直出，如 2026年12月8日 周二） */
  dateBlock: string = '';
  matches: LolScheduleMatch[] = [];
}

export class LolScheduleData {
  anchorMatchId: string = '';
  days: LolScheduleDay[] = [];
}

/** 赛事详情页导航参数（JSON 字符串透传，首帧零网络先渲染比分头） */
export class LolMatchNavPayload {
  matchId: string = '';
  businessType: string = '';
  subMatchBusinessType: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  homeName: string = '';
  awayName: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  /** 完整阶段名（LCC单循环积分赛） */
  intro: string = '';
  /** 阶段短名（单循环积分赛） */
  stageShort: string = '';
  status: string = '';
  statusDesc: string = '';
  scoreCountText: string = '';
  timeText: string = '';
  dateLabel: string = '';
}

/** 评分树的一局（第3局/第2局/第1局） */
/** 跳转选手个人评分与评论页（复用 PlayerScoreDetailPage，league='LOL' 走电竞 BPL 主体） */
export class EsportsPlayerNavPayload {
  matchId: string = '';
  playerId: string = '';
  fallbackName: string = '';
  teamId: string = '';
  league: string = 'LOL';
  homeScore: string = '';
  awayScore: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeTeamName: string = '';
  awayTeamName: string = '';
  teamLogo: string = '';
  subjectBizType: string = '';
  subjectNo: string = '';
  row: PlayerScoreRow = new PlayerScoreRow();
}

export class LolGameInfo {
  /** 局树节点 ID（groupAndSubNodes 查选手用） */
  nodeId: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  boNum: number = 0;
  name: string = '';
}

/** 评分主体根信息（比赛元信息 + 局列表） */
export class LolScoreRoot {
  rootNodeId: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  /** 顶部赛事简称（LCC / LPL / 亚运会） */
  compShort: string = '';
  /** 中间阶段名（单循环积分赛） */
  stageText: string = '';
  homeTeamId: string = '';
  awayTeamId: string = '';
  homeName: string = '';
  awayName: string = '';
  homeLogo: string = '';
  awayLogo: string = '';
  homeScore: string = '';
  awayScore: string = '';
  totalBoNum: number = 0;
  /** 按局数倒序（第3局、第2局、第1局），与官方一致 */
  games: LolGameInfo[] = [];
}

/** 选手单局评分卡数据 */
export class LolPlayerScore {
  playerId: string = '';
  itemId: string = '';
  outBizType: string = '';
  outBizNo: string = '';
  teamId: string = '';
  /** home / away */
  side: string = '';
  name: string = '';
  avatar: string = '';
  scoreAvg: number = 0;
  scoreCount: number = 0;
  hotComment: string = '';
  hotCommentLight: number = 0;
}

/** 积分榜单行 */
export class LolStandingRow {
  rank: number = 0;
  teamId: string = '';
  name: string = '';
  logo: string = '';
  win: number = 0;
  loss: number = 0;
  gameDiff: number = 0;
  /** 胜/负（如 4/0） */
  recordText: string = '';
  /** 净胜小局（如 +6） */
  diffText: string = '';
}

export class LolStandingBoard {
  title: string = '积分榜';
  rows: LolStandingRow[] = [];
}

/* ==================== DTO（仅内部解析） ==================== */

interface NewsBadgeDto {
  name?: string;
}

interface NewsDto {
  nid?: string | number;
  tid?: string | number | null;
  title?: string;
  img?: string;
  lights?: number;
  replies?: number;
  publishTime?: string;
  type?: string;
  badge?: NewsBadgeDto[];
}

interface NewsResultDto {
  news?: NewsDto[];
}

interface NewsRespDto {
  result?: NewsResultDto;
}

interface MemberInfoDto {
  memberName?: string;
  memberLogo?: string;
  memberBaseScore?: string | null;
  memberId?: string;
}

interface AgainstInfoDto {
  memberInfos?: MemberInfoDto[];
}

interface ScoreKeyDto {
  outBizType?: string;
  outBizNo?: string;
}

interface ScheduleMatchDto {
  matchId?: string;
  businessType?: string;
  subMatchBusinessType?: string;
  matchStatus?: string;
  matchStatusDesc?: string;
  matchStartTimeStamp?: string;
  matchStartDate?: string;
  matchIntroduction?: string;
  matchName?: string;
  scoreCountText?: string;
  liveRoomLink?: string;
  againstInfo?: AgainstInfoDto;
  scoreItemKey?: ScoreKeyDto | null;
}

interface ScheduleDayDto {
  dayTime?: string;
  dateBlock?: string;
  matchData?: ScheduleMatchDto[];
}

interface ScheduleResultDto {
  anchorMatchId?: string;
  dayGameData?: ScheduleDayDto[];
}

interface ScheduleRespDto {
  result?: ScheduleResultDto;
}

interface HotCommentDto {
  commentContent?: string;
  lightCount?: number;
  score?: number;
}

interface TreeNodeDto {
  bizId?: string | number;
  bizType?: string;
  name?: string;
  image?: string[] | null;
  scoreAvg?: number;
  scorePersonCount?: number;
  scoreDistribution?: Record<string, number>;
  bgColor?: string;
  infoJson?: Record<string, Object>;
  hotCommentModels?: HotCommentDto[] | null;
}

interface SubWrapDto {
  node?: TreeNodeDto;
  nodeId?: number;
  subNodes?: SubWrapDto[];
  subNodeCount?: number;
}

interface SelfDataDto {
  nodeId?: number;
  detail?: TreeNodeDto;
}

interface SelfRespDto {
  data?: SelfDataDto;
}

interface NodePageDto {
  data?: SubWrapDto[];
  totalCount?: number;
}

interface GroupDataDto {
  nodePageResult?: NodePageDto;
}

interface GroupRespDto {
  data?: GroupDataDto;
}

class CachedSchedule {
  time: number = 0;
  data: LolScheduleData = new LolScheduleData();
}

class TeamCounter {
  id: string = '';
  count: number = 0;
  name: string = '';
  logo: string = '';
  win: number = 0;
  loss: number = 0;
  gw: number = 0;
  gl: number = 0;
}

export class LolApi {
  private static readonly BPL: string = 'https://games.mobileapi.hupu.com/1/8.0.99/bplcommentapi';
  private static readonly SCHEDULE_URL: string =
    'https://match-api.hupu.com/1/8.2.10/matchallapi/bff/standard/getScheduleListByTagForH5';
  private static readonly NEWS_URL: string =
    'https://games.mobileapi.hupu.com/basketballapi/news/m/newsList';

  /** 赛程缓存（60s）与在途合并 */
  private static scheduleCache: Map<string, CachedSchedule> = new Map<string, CachedSchedule>();
  private static scheduleInflight: Map<string, Promise<LolScheduleData>> = new Map<string, Promise<LolScheduleData>>();

  /** BPL 比赛根节点缓存（按 outBizType_outBizNo） */
  private static rootCache: Map<string, Promise<LolScoreRoot>> = new Map<string, Promise<LolScoreRoot>>();
  /** 每局选手列表缓存（按局 nodeId） */
  private static gamePlayersCache: Map<string, Promise<LolPlayerScore[]>> = new Map<string, Promise<LolPlayerScore[]>>();
  /** 每场比赛选手归属映射缓存（rootNodeId → 选手 key → 是否主队） */
  private static teamSideCache: Map<string, Promise<Map<string, boolean>>> = new Map<string, Promise<Map<string, boolean>>>();

  /* ---------------- 1. 官方 LoL 资讯流 ---------------- */

  /**
   * 英雄联盟官方资讯（官方 H5 m.hupu.com/gg 英雄联盟 tab 同源接口）。
   * 首屏传 page=1, cursor=''；上拉传 cursor=上一页最后一条 nid。
   * 过滤无 tid 的商业外链广告，保留带 tid 的所有类型（含 LINK 类型的 [101夜话]）。
   */
  static async getNews(page: number, cursor: string): Promise<LolNewsPage> {
    let url: string = `${LolApi.NEWS_URL}?tagCode=lol`;
    if (page > 1 && cursor.length > 0) {
      url += `&newsId=${encodeURIComponent(cursor)}`;
    }
    const resp: NewsRespDto = await HttpManager.getJson<NewsRespDto>(url);
    const list: NewsDto[] = resp.result?.news ?? [];
    const result: LolNewsPage = new LolNewsPage();
    for (const d of list) {
      const tid: string = d.tid === undefined || d.tid === null ? '' : String(d.tid);
      if (tid.length === 0) {
        continue;
      }
      const it: LolNewsItem = new LolNewsItem();
      it.tid = tid;
      it.nid = d.nid === undefined || d.nid === null ? '' : String(d.nid);
      let title: string = htmlToText(d.title ?? '').trim();
      if (title.indexOf('[流言板]') === 0) {
        title = title.substring(5).trim();
      }
      it.title = title;
      it.img = d.img ?? '';
      it.replies = d.replies ?? 0;
      it.lights = d.lights ?? 0;
      it.publishTime = d.publishTime ?? '';
      it.isVideo = (d.type ?? '') === 'VIDEO';
      result.items.push(it);
    }
    // 游标必须取原始列表最后一项的 nid（与官方 H5 一致；最后一项即便是广告也有 nid）
    let lastNid: string = '';
    for (let i: number = list.length - 1; i >= 0; i--) {
      const n: NewsDto = list[i];
      if (n.nid !== undefined && n.nid !== null && String(n.nid).length > 0) {
        lastNid = String(n.nid);
        break;
      }
    }
    result.cursor = lastNid.length > 0 ? lastNid : (result.items.length > 0 ? result.items[result.items.length - 1].nid : '');
    result.hasMore = list.length >= 10 && result.cursor.length > 0;
    return result;
  }

  /* ---------------- 2. 电竞赛程（赛程 / LPL赛程 / LCK赛程） ---------------- */

  /** businessId: lol（全部赛程） / lpl（LPL赛程） / lck（LCK赛程） */
  static getSchedule(businessId: string, forceRefresh: boolean = false): Promise<LolScheduleData> {
    const key: string = businessId;
    if (!forceRefresh) {
      const c: CachedSchedule | undefined = LolApi.scheduleCache.get(key);
      if (c !== undefined && Date.now() - c.time < 60000) {
        return Promise.resolve(c.data);
      }
      const inflight: Promise<LolScheduleData> | undefined = LolApi.scheduleInflight.get(key);
      if (inflight !== undefined) {
        return inflight;
      }
    }
    const p: Promise<LolScheduleData> = LolApi.fetchSchedule(businessId)
      .then((d: LolScheduleData) => {
        const c: CachedSchedule = new CachedSchedule();
        c.time = Date.now();
        c.data = d;
        LolApi.scheduleCache.set(key, c);
        LolApi.scheduleInflight.delete(key);
        return d;
      })
      .catch((e: Error) => {
        LolApi.scheduleInflight.delete(key);
        throw e;
      });
    LolApi.scheduleInflight.set(key, p);
    return p;
  }

  private static async fetchSchedule(businessId: string): Promise<LolScheduleData> {
    const url: string =
      `${LolApi.SCHEDULE_URL}?businessType=common&datasource=navigation&businessId=${encodeURIComponent(businessId)}`;
    const resp: ScheduleRespDto = await HttpManager.getJson<ScheduleRespDto>(url);
    const res: ScheduleResultDto | undefined = resp.result;
    const out: LolScheduleData = new LolScheduleData();
    out.anchorMatchId = res?.anchorMatchId ?? '';
    const days: ScheduleDayDto[] = res?.dayGameData ?? [];
    for (const dd of days) {
      const day: LolScheduleDay = new LolScheduleDay();
      day.dayTime = dd.dayTime ?? '';
      day.dateBlock = dd.dateBlock ?? dd.dayTime ?? '';
      const ms: ScheduleMatchDto[] = dd.matchData ?? [];
      for (const m of ms) {
        const item: LolScheduleMatch = LolApi.mapScheduleMatch(m);
        if (item.matchId.length > 0) {
          day.matches.push(item);
        }
      }
      if (day.matches.length > 0 || day.dayTime.length > 0) {
        out.days.push(day);
      }
    }
    return out;
  }

  private static mapScheduleMatch(m: ScheduleMatchDto): LolScheduleMatch {
    const it: LolScheduleMatch = new LolScheduleMatch();
    it.matchId = m.matchId ?? '';
    it.businessType = m.businessType ?? '';
    it.subMatchBusinessType = m.subMatchBusinessType ?? '';
    it.matchStatus = m.matchStatus ?? '';
    it.matchStatusDesc = m.matchStatusDesc ?? '';
    it.matchStartTimeStamp = m.matchStartTimeStamp ?? '';
    it.matchStartDate = m.matchStartDate ?? '';
    it.matchIntroduction = m.matchIntroduction ?? '';
    it.matchName = m.matchName ?? '';
    it.scoreCountText = m.scoreCountText ?? '';
    it.liveRoomLink = m.liveRoomLink ?? '';
    const mi: MemberInfoDto[] = m.againstInfo?.memberInfos ?? [];
    if (mi.length >= 1) {
      it.homeName = mi[0].memberName ?? '';
      it.homeLogo = LolApi.fixUrl(mi[0].memberLogo ?? '');
      it.homeScore = mi[0].memberBaseScore ?? '';
      it.homeTeamId = mi[0].memberId ?? '';
    }
    if (mi.length >= 2) {
      it.awayName = mi[1].memberName ?? '';
      it.awayLogo = LolApi.fixUrl(mi[1].memberLogo ?? '');
      it.awayScore = mi[1].memberBaseScore ?? '';
      it.awayTeamId = mi[1].memberId ?? '';
    }
    const sk: ScoreKeyDto | null | undefined = m.scoreItemKey;
    if (sk !== null && sk !== undefined) {
      it.outBizType = sk.outBizType ?? '';
      it.outBizNo = sk.outBizNo ?? '';
    }
    it.timeText = LolApi.formatClock(it.matchStartTimeStamp);
    return it;
  }

  static navParamOf(m: LolScheduleMatch): string {
    const p: LolMatchNavPayload = new LolMatchNavPayload();
    p.matchId = m.matchId;
    p.businessType = m.businessType;
    p.subMatchBusinessType = m.subMatchBusinessType;
    p.outBizType = m.outBizType;
    p.outBizNo = m.outBizNo;
    p.homeName = m.homeName;
    p.awayName = m.awayName;
    p.homeLogo = m.homeLogo;
    p.awayLogo = m.awayLogo;
    p.homeScore = m.homeScore;
    p.awayScore = m.awayScore;
    p.intro = m.matchIntroduction;
    p.stageShort = m.matchName;
    p.status = m.matchStatus;
    p.statusDesc = m.matchStatusDesc;
    p.scoreCountText = m.scoreCountText;
    p.timeText = m.timeText;
    p.dateLabel = m.matchStartDate;
    return JSON.stringify(p);
  }

  /** 首页顶部赛程条挑选：进行中优先，其次今天/最近未来/最近过去日，凑满 4~6 场 */
  static pickStripMatches(days: LolScheduleDay[]): LolScheduleMatch[] {
    const now: Date = new Date();
    const y: number = now.getFullYear();
    const mo: number = now.getMonth() + 1;
    const da: number = now.getDate();
    const today: string = `${y}-${mo < 10 ? '0' + mo : mo}-${da < 10 ? '0' + da : da}`;
    const liveList: LolScheduleMatch[] = [];
    for (const d of days) {
      for (const m of d.matches) {
        if (LolApi.isLiveStatus(m.matchStatus, m.matchStatusDesc)) {
          liveList.push(m);
        }
      }
    }
    // 选基准日：今天有比赛 > 最近未来 > 最近过去
    let baseDay: LolScheduleDay | null = null;
    let pastDay: LolScheduleDay | null = null;
    for (const d of days) {
      if (d.dayTime === today) {
        baseDay = d;
        break;
      }
      if (d.dayTime > today) {
        if (baseDay === null || d.dayTime < baseDay.dayTime) {
          baseDay = d;
        }
      } else {
        if (pastDay === null || d.dayTime > pastDay.dayTime) {
          pastDay = d;
        }
      }
    }
    if (baseDay === null) {
      baseDay = pastDay;
    }
    const result: LolScheduleMatch[] = [];
    const seen: Set<string> = new Set<string>();
    for (const m of liveList) {
      if (result.length >= 4) {
        break;
      }
      if (!seen.has(m.matchId)) {
        seen.add(m.matchId);
        result.push(m);
      }
    }
    if (baseDay !== null) {
      for (const m of baseDay.matches) {
        if (result.length >= 6) {
          break;
        }
        if (!seen.has(m.matchId)) {
          seen.add(m.matchId);
          result.push(m);
        }
      }
    }
    // 基准日不足 4 场时，从相邻日期（未来优先）补齐到 4 场
    if (result.length < 4) {
      const sorted: LolScheduleDay[] = days.slice().sort((a: LolScheduleDay, b: LolScheduleDay): number => {
        const af: boolean = a.dayTime >= today;
        const bf: boolean = b.dayTime >= today;
        if (af && bf) {
          return a.dayTime < b.dayTime ? -1 : (a.dayTime > b.dayTime ? 1 : 0);
        }
        if (af !== bf) {
          return af ? -1 : 1;
        }
        return a.dayTime > b.dayTime ? -1 : (a.dayTime < b.dayTime ? 1 : 0);
      });
      for (const d of sorted) {
        for (const m of d.matches) {
          if (result.length >= 4) {
            break;
          }
          if (!seen.has(m.matchId)) {
            seen.add(m.matchId);
            result.push(m);
          }
        }
      }
    }
    return result;
  }

  static isLiveStatus(status: string, statusDesc: string): boolean {
    return status === 'INPROGRESS' || status === 'STARTED' || statusDesc.indexOf('进行') >= 0;
  }

  static isDoneStatus(status: string, statusDesc: string): boolean {
    return status === 'COMPLETED' || status === 'FINISHED' || statusDesc.indexOf('结束') >= 0;
  }

  /* ---------------- 3. BPL 评分树（比赛根节点 → 各局 → 选手） ---------------- */

  static getScoreRoot(outBizType: string, outBizNo: string): Promise<LolScoreRoot> {
    const key: string = `${outBizType}_${outBizNo}`;
    let p: Promise<LolScoreRoot> | undefined = LolApi.rootCache.get(key);
    if (p === undefined) {
      p = LolApi.fetchScoreRoot(outBizType, outBizNo).catch((e: Error) => {
        LolApi.rootCache.delete(key);
        throw e;
      });
      LolApi.capMap(LolApi.rootCache, 48);
      LolApi.rootCache.set(key, p);
    }
    return p;
  }

  private static async fetchScoreRoot(outBizType: string, outBizNo: string): Promise<LolScoreRoot> {
    const url: string = `${LolApi.BPL}/bpl/score_tree/getSelfByBizKey?outBizType=${encodeURIComponent(outBizType)}&outBizNo=${encodeURIComponent(outBizNo)}`;
    const resp: SelfRespDto = await HttpManager.getJson<SelfRespDto>(url);
    const data: SelfDataDto | undefined = resp.data;
    const root: LolScoreRoot = new LolScoreRoot();
    root.outBizType = outBizType;
    root.outBizNo = outBizNo;
    root.rootNodeId = data?.nodeId !== undefined ? String(data.nodeId) : '';
    const det: TreeNodeDto | undefined = data?.detail;
    const ij: Record<string, Object> | undefined = det?.infoJson;
    root.compShort = LolApi.infoFirst(ij, 'competitionTypeCn');
    root.stageText = LolApi.infoFirst(ij, 'competitionStageTypeCn');
    root.homeTeamId = LolApi.infoFirst(ij, 'homeTeamId');
    root.awayTeamId = LolApi.infoFirst(ij, 'awayTeamId');
    root.homeName = LolApi.infoFirst(ij, 'homeTeamName');
    root.awayName = LolApi.infoFirst(ij, 'awayTeamName');
    root.homeLogo = LolApi.fixUrl(LolApi.infoFirst(ij, 'homeTeamLogo'));
    root.awayLogo = LolApi.fixUrl(LolApi.infoFirst(ij, 'awayTeamLogo'));
    root.homeScore = LolApi.infoFirst(ij, 'homeTeamScore');
    root.awayScore = LolApi.infoFirst(ij, 'awayTeamScore');
    root.totalBoNum = LolApi.parseIntSafe(LolApi.infoFirst(ij, 'totalBoNum'), 0);
    if (root.rootNodeId.length === 0) {
      return root;
    }
    const gUrl: string = `${LolApi.BPL}/bff/bpl/score_tree/groupAndSubNodes?nodeId=${root.rootNodeId}&page=1&pageSize=100`;
    const gResp: GroupRespDto = await HttpManager.getJson<GroupRespDto>(gUrl);
    const wraps: SubWrapDto[] = gResp.data?.nodePageResult?.data ?? [];
    for (const w of wraps) {
      const wn: TreeNodeDto | undefined = w.node;
      if (wn === undefined) {
        continue;
      }
      const g: LolGameInfo = new LolGameInfo();
      g.nodeId = w.nodeId !== undefined ? String(w.nodeId) : '';
      g.outBizType = wn.bizType ?? '';
      g.outBizNo = wn.bizId !== undefined ? String(wn.bizId) : '';
      g.boNum = LolApi.parseIntSafe(LolApi.infoFirst(wn.infoJson, 'boNum'), 0);
      if (g.boNum <= 0) {
        g.boNum = LolApi.extractBoNumFromName(wn.name ?? '');
      }
      g.name = wn.name ?? (g.boNum > 0 ? `第${g.boNum}局` : '对局');
      if (g.nodeId.length > 0) {
        root.games.push(g);
      }
    }
    // 官方胶囊顺序：第3局、第2局、第1局（局数倒序）
    root.games.sort((a: LolGameInfo, b: LolGameInfo): number => b.boNum - a.boNum);
    return root;
  }

  /** 拉取某局的完整选手评分列表（含队伍归属 side='home'/'away'） */
  static getGamePlayers(root: LolScoreRoot, game: LolGameInfo, matchId: string = ''): Promise<LolPlayerScore[]> {
    const key: string = `${root.outBizType}_${root.outBizNo}_${game.nodeId}`;
    let p: Promise<LolPlayerScore[]> | undefined = LolApi.gamePlayersCache.get(key);
    if (p === undefined) {
      p = LolApi.fetchGamePlayers(root, game, matchId).catch((e: Error) => {
        LolApi.gamePlayersCache.delete(key);
        throw e;
      });
      LolApi.capMap(LolApi.gamePlayersCache, 48);
      LolApi.gamePlayersCache.set(key, p);
    }
    return p;
  }

  private static async fetchGamePlayers(root: LolScoreRoot, game: LolGameInfo,
    matchId: string): Promise<LolPlayerScore[]> {
    let wraps: SubWrapDto[] = [];
    try {
      const url: string =
        `${LolApi.BPL}/bff/bpl/score_tree/groupAndSubNodes?nodeId=${game.nodeId}&page=1&pageSize=50`;
      const resp: GroupRespDto = await HttpManager.getJson<GroupRespDto>(url);
      wraps = resp.data?.nodePageResult?.data ?? [];
    } catch (e) {
      wraps = [];
    }
    const result: LolPlayerScore[] = [];
    for (const w of wraps) {
      const sn: TreeNodeDto | undefined = w.node;
      if (sn === undefined) {
        continue;
      }
      // 过滤 BP 英雄组合条目（名字形如 魔腾/卢锡安/...），只保留选手卡片
      const nm: string = sn.name ?? '';
      if (nm.length === 0 || nm.indexOf('/') >= 0) {
        continue;
      }
      const p: LolPlayerScore = new LolPlayerScore();
      p.playerId = sn.bizId !== undefined ? String(sn.bizId) : '';
      p.itemId = LolApi.infoFirst(sn.infoJson, 'itemId');
      p.outBizType = sn.bizType ?? '';
      p.outBizNo = sn.bizId !== undefined ? String(sn.bizId) : '';
      p.name = nm;
      const imgs: string[] = sn.image ?? [];
      p.avatar = imgs.length > 0 ? LolApi.fixUrl(imgs[0]) : LolApi.fixUrl(LolApi.infoFirst(sn.infoJson, 'pics_1x1'));
      p.scoreAvg = sn.scoreAvg ?? 0;
      p.scoreCount = sn.scorePersonCount ?? 0;
      const hcs: HotCommentDto[] = sn.hotCommentModels ?? [];
      if (hcs.length > 0) {
        p.hotComment = htmlToText(hcs[0].commentContent ?? '').trim();
        p.hotCommentLight = hcs[0].lightCount ?? 0;
      }
      // 直接 teamId 归属（lol_item 自带）
      const directTid: string = LolApi.infoFirst(sn.infoJson, 'teamId');
      if (directTid.length > 0) {
        if (directTid === root.homeTeamId) {
          p.side = 'home';
          p.teamId = root.homeTeamId;
        } else if (directTid === root.awayTeamId) {
          p.side = 'away';
          p.teamId = root.awayTeamId;
        }
      }
      result.push(p);
    }

    // 若存在未识别归属的选手（common_sports_third），用同赛事其他对阵参考集投票归属
    let needInfer: boolean = false;
    for (const p of result) {
      if (p.side.length === 0) {
        needInfer = true;
        break;
      }
    }
    if (needInfer && result.length > 0) {
      try {
        const sideMap: Map<string, boolean> = await LolApi.getTeamSideMap(root, matchId);
        for (const p of result) {
          if (p.side.length > 0) {
            continue;
          }
          const k1: string = p.itemId.length > 0 ? `i:${p.itemId}` : '';
          const k2: string = `n:${p.name}`;
          let isHome: boolean | undefined = undefined;
          if (k1.length > 0 && sideMap.has(k1)) {
            isHome = sideMap.get(k1);
          } else if (sideMap.has(k2)) {
            isHome = sideMap.get(k2);
          }
          if (isHome !== undefined) {
            p.side = isHome ? 'home' : 'away';
            p.teamId = isHome ? root.homeTeamId : root.awayTeamId;
          }
        }
      } catch (e) {
      }
      // 剩余未判定归属的替补/新上场选手：补到当前人数较少的一方，保证两队都有人且不丢选手
      for (const p of result) {
        if (p.side.length > 0) {
          continue;
        }
        let hc: number = 0;
        let ac: number = 0;
        for (const q of result) {
          if (q.side === 'home') {
            hc++;
          } else if (q.side === 'away') {
            ac++;
          }
        }
        p.side = hc <= ac ? 'home' : 'away';
        p.teamId = p.side === 'home' ? root.homeTeamId : root.awayTeamId;
      }
    }
    return result;
  }

  /**
   * 为没有 teamId 的选手（LCC 等 common_sports_third 树）计算选手→队伍映射。
   * 原理：从赛程中取主队其它对阵、客队其它对阵的选手名单做交叉投票，
   * 某选手出现在主队其它场次次数多于客队其它场次即判归主队（roster 稳定，实测 5:5 精准分开）。
   */
  private static getTeamSideMap(root: LolScoreRoot, matchId: string): Promise<Map<string, boolean>> {
    const key: string = root.rootNodeId;
    let p: Promise<Map<string, boolean>> | undefined = LolApi.teamSideCache.get(key);
    if (p === undefined) {
      p = LolApi.buildTeamSideMap(root, matchId).catch((e: Error) => {
        LolApi.teamSideCache.delete(key);
        throw e;
      });
      LolApi.capMap(LolApi.teamSideCache, 40);
      LolApi.teamSideCache.set(key, p);
    }
    return p;
  }

  private static async buildTeamSideMap(root: LolScoreRoot, matchId: string): Promise<Map<string, boolean>> {
    const out: Map<string, boolean> = new Map<string, boolean>();
    if (root.homeTeamId.length === 0 && root.awayTeamId.length === 0) {
      return out;
    }
    let sched: LolScheduleData | null = null;
    try {
      sched = await LolApi.getSchedule('lol');
    } catch (e) {
      return out;
    }
    const all: LolScheduleMatch[] = [];
    for (const d of sched.days) {
      for (const m of d.matches) {
        all.push(m);
      }
    }
    const homeRefs: LolScheduleMatch[] = [];
    const awayRefs: LolScheduleMatch[] = [];
    for (const m of all) {
      if (m.matchId === matchId || m.outBizNo.length === 0) {
        continue;
      }
      const involvesHome: boolean = root.homeTeamId.length > 0 &&
        (m.homeTeamId === root.homeTeamId || m.awayTeamId === root.homeTeamId);
      const involvesAway: boolean = root.awayTeamId.length > 0 &&
        (m.homeTeamId === root.awayTeamId || m.awayTeamId === root.awayTeamId);
      if (involvesHome && homeRefs.length < 4) {
        homeRefs.push(m);
      } else if (involvesAway && awayRefs.length < 4) {
        awayRefs.push(m);
      }
    }
    const homeCounts: Map<string, number> = new Map<string, number>();
    const awayCounts: Map<string, number> = new Map<string, number>();

    const collect = async (refs: LolScheduleMatch[], counter: Map<string, number>): Promise<void> => {
      const tasks: Promise<void>[] = [];
      for (const rm of refs) {
        tasks.push(LolApi.fetchRefPlayerKeys(rm.outBizType, rm.outBizNo)
          .then((keys: Set<string>) => {
            keys.forEach((k: string) => {
              counter.set(k, (counter.get(k) ?? 0) + 1);
            });
          })
          .catch(() => {}));
      }
      await Promise.all(tasks);
    };
    await Promise.all([collect(homeRefs, homeCounts), collect(awayRefs, awayCounts)]);

    const allKeys: Set<string> = new Set<string>();
    homeCounts.forEach((v: number, k: string) => {
      allKeys.add(k);
    });
    awayCounts.forEach((v: number, k: string) => {
      allKeys.add(k);
    });
    allKeys.forEach((k: string) => {
      const h: number = homeCounts.get(k) ?? 0;
      const a: number = awayCounts.get(k) ?? 0;
      if (h !== a) {
        out.set(k, h > a);
      }
    });
    return out;
  }

  private static async fetchRefPlayerKeys(outBizType: string, outBizNo: string): Promise<Set<string>> {
    const url: string =
      `${LolApi.BPL}/bpl/score_tree/getSelfByBizKey?outBizType=${encodeURIComponent(outBizType)}&outBizNo=${encodeURIComponent(outBizNo)}`;
    const resp: SelfRespDto = await HttpManager.getJson<SelfRespDto>(url);
    const rid: number | undefined = resp.data?.nodeId;
    const keys: Set<string> = new Set<string>();
    if (rid === undefined) {
      return keys;
    }
    const gUrl: string = `${LolApi.BPL}/bff/bpl/score_tree/groupAndSubNodes?nodeId=${rid}&page=1&pageSize=100`;
    const gResp: GroupRespDto = await HttpManager.getJson<GroupRespDto>(gUrl);
    const wraps: SubWrapDto[] = gResp.data?.nodePageResult?.data ?? [];
    for (const w of wraps) {
      const subs: SubWrapDto[] = w.subNodes ?? [];
      for (const sw of subs) {
        const sn: TreeNodeDto | undefined = sw.node;
        if (sn === undefined || (sn.name ?? '').indexOf('/') >= 0) {
          continue;
        }
        const iid: string = LolApi.infoFirst(sn.infoJson, 'itemId');
        if (iid.length > 0) {
          keys.add(`i:${iid}`);
        }
        if ((sn.name ?? '').length > 0) {
          keys.add(`n:${sn.name}`);
        }
      }
    }
    return keys;
  }

  /* ---------------- 4. 积分榜（由同阶段已结束赛程比分精确统计） ---------------- */

  /**
   * 统计同阶段（matchIntroduction 一致）已结束比赛的：
   * - 胜/负：大场（系列赛）胜场 / 负场
   * - +/-：净胜小局数（所有已结束场次赢得的小局总数 - 输掉的小局总数）
   * 实测 LCC 单循环积分赛结果 GBS 4/0 +6、PIG 2/2 +1 与官方截图完全一致。
   */
  static async getStandings(intro: string, stageText: string, stageShort: string): Promise<LolStandingBoard> {
    const board: LolStandingBoard = new LolStandingBoard();
    board.title = LolApi.standingsTitle(stageText, stageShort, intro);
    let sched: LolScheduleData | null = null;
    try {
      sched = await LolApi.getSchedule('lol');
    } catch (e) {
      sched = null;
    }
    let matches: LolScheduleMatch[] = LolApi.filterStageMatches(sched, intro);
    if (matches.length < 2) {
      // 兜底尝试 LPL / LCK 赛程源
      const extra: LolScheduleMatch[] = [];
      await Promise.all([LolApi.getSchedule('lpl').catch(() => null), LolApi.getSchedule('lck').catch(() => null)]
        .map(async (p: Promise<LolScheduleData | null>) => {
          const s: LolScheduleData | null = await p;
          for (const m of LolApi.filterStageMatches(s, intro)) {
            extra.push(m);
          }
        }));
      if (extra.length > matches.length) {
        matches = extra;
      }
    }

    const map: Map<string, TeamCounter> = new Map<string, TeamCounter>();
    const ensure = (id: string, name: string, logo: string): TeamCounter => {
      let tc: TeamCounter | undefined = map.get(id);
      if (tc === undefined) {
        tc = new TeamCounter();
        tc.id = id;
        tc.name = name;
        tc.logo = logo;
        map.set(id, tc);
      } else {
        if (tc.name.length === 0) {
          tc.name = name;
        }
        if (tc.logo.length === 0) {
          tc.logo = logo;
        }
      }
      return tc;
    };

    for (const m of matches) {
      const hId: string = m.homeTeamId.length > 0 ? m.homeTeamId : m.homeName;
      const aId: string = m.awayTeamId.length > 0 ? m.awayTeamId : m.awayName;
      if (hId.length === 0 || aId.length === 0 || hId === aId) {
        continue;
      }
      const ht: TeamCounter = ensure(hId, m.homeName, m.homeLogo);
      const at: TeamCounter = ensure(aId, m.awayName, m.awayLogo);
      if (!LolApi.isDoneStatus(m.matchStatus, m.matchStatusDesc)) {
        continue;
      }
      if (m.homeScore.length === 0 && m.awayScore.length === 0) {
        continue;
      }
      const hs: number = LolApi.parseIntSafe(m.homeScore, 0);
      const as: number = LolApi.parseIntSafe(m.awayScore, 0);
      ht.gw += hs;
      ht.gl += as;
      at.gw += as;
      at.gl += hs;
      if (hs > as) {
        ht.win += 1;
        at.loss += 1;
      } else if (as > hs) {
        at.win += 1;
        ht.loss += 1;
      }
    }

    const list: TeamCounter[] = [];
    map.forEach((v: TeamCounter) => {
      list.push(v);
    });
    list.sort((a: TeamCounter, b: TeamCounter): number => {
      if (a.win !== b.win) {
        return b.win - a.win;
      }
      const da: number = a.gw - a.gl;
      const db: number = b.gw - b.gl;
      if (da !== db) {
        return db - da;
      }
      if (a.gw !== b.gw) {
        return b.gw - a.gw;
      }
      return a.loss - b.loss;
    });
    for (let i: number = 0; i < list.length; i++) {
      const t: TeamCounter = list[i];
      const row: LolStandingRow = new LolStandingRow();
      row.rank = i + 1;
      row.teamId = t.id;
      row.name = t.name;
      row.logo = t.logo;
      row.win = t.win;
      row.loss = t.loss;
      row.gameDiff = t.gw - t.gl;
      row.recordText = `${t.win}/${t.loss}`;
      row.diffText = row.gameDiff > 0 ? `+${row.gameDiff}` : `${row.gameDiff}`;
      board.rows.push(row);
    }
    return board;
  }

  private static filterStageMatches(sched: LolScheduleData | null, intro: string): LolScheduleMatch[] {
    const out: LolScheduleMatch[] = [];
    if (sched === null || intro.length === 0) {
      return out;
    }
    for (const d of sched.days) {
      for (const m of d.matches) {
        if (m.matchIntroduction === intro) {
          out.push(m);
        }
      }
    }
    return out;
  }

  static standingsTitle(stageText: string, stageShort: string, intro: string): string {
    let s: string = stageText.length > 0 ? stageText : stageShort;
    if (s.length === 0) {
      // 从完整 intro 提取（如 LCC单循环积分赛 → 单循环积分赛）
      s = intro;
      const prefix: string = LolApi.extractCompPrefix(intro);
      if (prefix.length > 0 && s.indexOf(prefix) === 0) {
        s = s.substring(prefix.length);
      }
    }
    if (s.endsWith('积分赛')) {
      return s.substring(0, s.length - 1) + '榜';
    }
    if (s.endsWith('赛')) {
      return s + '积分榜';
    }
    return (s.length > 0 ? s : '') + '积分榜';
  }

  /** 从 matchIntroduction 中提取赛事简称前缀（如 LCC单循环积分赛 → LCC，LPL第一赛段 → LPL） */
  static extractCompPrefix(intro: string): string {
    const m: RegExpExecArray | null = new RegExp('^[A-Za-z0-9]+').exec(intro);
    if (m !== null) {
      return m[0];
    }
    return '';
  }

  /* ---------------- 5. 电竞选手个人评分主体（供 PlayerScoreDetailPage 复用） ---------------- */

  /** 构造跳转选手个人评分页参数（首帧凭 row 立即渲染资料卡并直接按 outBizNo 拉评论） */
  static playerNavParam(p: LolPlayerScore, matchId: string, homeName: string, awayName: string,
    homeScore: string, awayScore: string, homeLogo: string, awayLogo: string): string {
    const nav: EsportsPlayerNavPayload = new EsportsPlayerNavPayload();
    nav.matchId = matchId;
    nav.playerId = p.itemId.length > 0 ? p.itemId : p.playerId;
    nav.fallbackName = p.name;
    nav.teamId = p.teamId;
    nav.league = 'LOL';
    nav.homeScore = homeScore;
    nav.awayScore = awayScore;
    nav.homeLogo = homeLogo;
    nav.awayLogo = awayLogo;
    nav.homeTeamName = homeName;
    nav.awayTeamName = awayName;
    nav.teamLogo = p.side === 'away' ? awayLogo : homeLogo;
    nav.subjectBizType = p.outBizType.length > 0 ? p.outBizType : 'lol_item';
    nav.subjectNo = p.outBizNo;

    const r: PlayerScoreRow = new PlayerScoreRow();
    r.playerId = nav.playerId;
    r.teamId = p.teamId;
    r.name = p.name;
    r.photo = p.avatar;
    r.scoreAvg = p.scoreAvg;
    r.scoreCount = p.scoreCount;
    r.comment = p.hotComment;
    r.commentLights = p.hotCommentLight;
    r.commentStar = p.scoreAvg > 0 ? Math.round(p.scoreAvg / 2) : 0;
    nav.row = r;
    return JSON.stringify(nav);
  }

  /** 通过选手 BPL 节点（lol_item / common_sports_third）直接拉取完整分数、分布与主题色 */
  static async getPlayerSubject(outBizType: string, outBizNo: string): Promise<PlayerScoreSubject> {
    const url: string =
      `${LolApi.BPL}/bpl/score_tree/getSelfByBizKey?outBizType=${encodeURIComponent(outBizType)}&outBizNo=${encodeURIComponent(outBizNo)}`;
    const resp: SelfRespDto = await HttpManager.getJson<SelfRespDto>(url);
    const det: TreeNodeDto | undefined = resp.data?.detail;
    const s: PlayerScoreSubject = new PlayerScoreSubject();
    s.itemNo = det?.bizId !== undefined && det.bizId !== null ? String(det.bizId) : outBizNo;
    s.name = det?.name ?? '';
    s.scoreAvg = det?.scoreAvg ?? 0;
    s.scorePersonCount = det?.scorePersonCount ?? 0;
    const dist: Record<string, number> | undefined = det?.scoreDistribution;
    const bs: ScoreBucket[] = [];
    let bSum: number = 0;
    for (const key of ['2', '4', '6', '8', '10']) {
      const b: ScoreBucket = new ScoreBucket();
      b.score = parseInt(key, 10);
      b.count = dist !== undefined ? (dist[key] ?? 0) : 0;
      if (b.count < 0) {
        b.count = 0;
      }
      bSum += b.count;
      bs.push(b);
    }
    s.buckets = bSum > 0 ? bs : [];
    if (s.scorePersonCount <= 0) {
      s.scorePersonCount = bSum;
    }
    const imgs: string[] = det?.image ?? [];
    if (imgs.length > 0) {
      s.photo = LolApi.fixUrl(imgs[0]);
    } else {
      s.photo = LolApi.fixUrl(LolApi.infoFirst(det?.infoJson, 'pics_1x1'));
    }
    // 电竞节点默认 bgColor 常为纯黑 #000000，置空让详情页使用清爽蓝色横幅
    const bg: string = det?.bgColor ?? '';
    s.bgColor = (bg.length > 0 && bg.toUpperCase() !== '#000000') ? bg : '';
    s.desc = LolApi.infoFirst(det?.infoJson, 'desc');
    return s;
  }

  /** 内存缓存 Map 容量上限（FIFO 淘汰最早写入项），防长期使用后对象无限驻留内存 */
  private static capMap<K, V>(m: Map<K, V>, maxSize: number): void {
    while (m.size >= maxSize) {
      let first: K | null = null;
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
    }
  }

  /* ---------------- 工具 ---------------- */

  private static infoFirst(ij: Record<string, Object> | undefined, key: string): string {
    if (ij === undefined) {
      return '';
    }
    const v: Object | undefined = ij[key];
    if (v === undefined || v === null) {
      return '';
    }
    if (Array.isArray(v)) {
      const arr: Object[] = v as Object[];
      if (arr.length > 0 && arr[0] !== undefined && arr[0] !== null) {
        return String(arr[0]);
      }
      return '';
    }
    return String(v);
  }

  private static parseIntSafe(s: string, defVal: number): number {
    const n: number = parseInt(s, 10);
    return isNaN(n) ? defVal : n;
  }

  private static extractBoNumFromName(name: string): number {
    const m: RegExpExecArray | null = new RegExp('(\\d+)').exec(name);
    if (m !== null) {
      return LolApi.parseIntSafe(m[1], 0);
    }
    return 0;
  }

  private static fixUrl(u: string): string {
    if (u.startsWith('//')) {
      return `https:${u}`;
    }
    if (u.startsWith('http://')) {
      return `https://${u.substring(7)}`;
    }
    return u;
  }

  private static formatClock(ts: string): string {
    if (ts.length === 0) {
      return '';
    }
    const ms: number = Number(ts);
    if (isNaN(ms) || ms <= 0) {
      return '';
    }
    const d: Date = new Date(ms);
    const hh: number = d.getHours();
    const mm: number = d.getMinutes();
    return `${hh < 10 ? '0' + hh : hh}:${mm < 10 ? '0' + mm : mm}`;
  }
}
