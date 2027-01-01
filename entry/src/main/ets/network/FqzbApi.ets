import { http } from '@kit.NetworkKit';

/**
 * 飞球直播（www.fqzb213.com）公开赛程/直播间接口 —— 仅用于可行性测试。
 *
 * 说明：该站为第三方聚合直播站，接口域名会轮换，且播放地址需客户端签名换取（未接入）。
 * 这里只调用无需登录的公开接口取赛程与 anchor_list（直播间列表），
 * 观看时直接在内嵌 WebView 打开对方的直播间页面，不解析也不保存任何播放地址。
 */

const DOMAINS: string[] = [
  'https://apc.j8w1d1r1p4g4q6t.cc',
  'https://apc.oktest.cc',
  'https://apc.uhrqbr9dsqndrsqda.com'
];

const UA: string =
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';

const REFERER: string = 'https://www.fqzb213.com/';

interface FqzbAnchorDto {
  user_id?: string;
  portrait?: string;
  user_nickname?: string;
  room_id?: string | number;
  status?: number;
  sport_id?: number;
  match_id?: number;
}

interface FqzbMatchDto {
  match_id?: number;
  match_status?: number;
  match_time?: number;
  sport_id?: number;
  alias_name?: string;
  home_name?: string;
  away_name?: string;
  home_score?: number;
  away_score?: number;
  match_hour?: string;
  live_status?: number;
  live_have_status?: number;
  anchor_list?: FqzbAnchorDto[] | null;
}

interface FqzbDayDto {
  date?: string;
  match_list?: FqzbMatchDto[] | null;
}

interface FqzbListRespDto {
  code?: number;
  message?: string;
  data?: FqzbDayDto[] | null;
}

interface FqzbDateDto {
  date?: string;
  match_date?: number;
  week?: string;
  nowa_days?: number;
}

interface FqzbDateRespDto {
  code?: number;
  message?: string;
  data?: FqzbDateDto[] | null;
}

/** 直播间（主播） */
export class FqzbAnchor {
  roomId: string = '';
  nickname: string = '';
  portrait: string = '';
}

/** 比赛条目（含直播间列表） */
export class FqzbMatch {
  matchId: string = '';
  sportId: string = '';
  league: string = '';
  homeName: string = '';
  awayName: string = '';
  homeScore: number = 0;
  awayScore: number = 0;
  /** 1 未开始 / 2 进行中 / 3 已结束 */
  status: number = 0;
  matchHour: string = '';
  anchors: FqzbAnchor[] = [];
}

export class FqzbApi {
  /** 当天（服务器日期）的 unix 秒时间戳；取不到日期列表时回退到本机今天零点 */
  static async getTodayTs(): Promise<number> {
    try {
      const text: string = await FqzbApi.getJson('/v161/matchs/date');
      const resp: FqzbDateRespDto = JSON.parse(text) as FqzbDateRespDto;
      const days: FqzbDateDto[] = resp.data ?? [];
      for (let i: number = 0; i < days.length; i++) {
        const d: FqzbDateDto = days[i];
        if (d.nowa_days === 1 && d.match_date !== undefined && d.match_date > 0) {
          return d.match_date;
        }
      }
    } catch (e) {
    }
    const now: Date = new Date();
    const local: Date = new Date(now.getFullYear(), now.getMonth(), now.getDate(), 0, 0, 0);
    return Math.floor(local.getTime() / 1000);
  }

  /**
   * 拉取某天某项目的比赛与直播间列表。
   * @param dayTs   unix 秒（当天 00:00）
   * @param sportId 1 足球 / 2 篮球
   */
  static async getMatches(dayTs: number, sportId: number): Promise<FqzbMatch[]> {
    const text: string = await FqzbApi.getJson(`/v161/matchs/list?date_time=${dayTs}&sport_id=${sportId}`);
    const resp: FqzbListRespDto = JSON.parse(text) as FqzbListRespDto;
    if (resp.code !== 200) {
      throw new Error(resp.message ?? '接口返回异常');
    }
    const out: FqzbMatch[] = [];
    const days: FqzbDayDto[] = resp.data ?? [];
    for (let i: number = 0; i < days.length; i++) {
      const list: FqzbMatchDto[] = days[i].match_list ?? [];
      for (let j: number = 0; j < list.length; j++) {
        const d: FqzbMatchDto = list[j];
        if (d.match_id === undefined) {
          continue;
        }
        const m: FqzbMatch = new FqzbMatch();
        m.matchId = `${d.match_id}`;
        m.sportId = `${d.sport_id ?? sportId}`;
        m.league = d.alias_name ?? '';
        m.homeName = d.home_name ?? '';
        m.awayName = d.away_name ?? '';
        m.homeScore = d.home_score ?? 0;
        m.awayScore = d.away_score ?? 0;
        m.status = d.match_status ?? 0;
        m.matchHour = d.match_hour ?? '';
        const anchors: FqzbAnchorDto[] = d.anchor_list ?? [];
        for (let k: number = 0; k < anchors.length; k++) {
          const a: FqzbAnchorDto = anchors[k];
          const rid: string = a.room_id === undefined ? '' : `${a.room_id}`;
          if (rid.length === 0) {
            continue;
          }
          const node: FqzbAnchor = new FqzbAnchor();
          node.roomId = rid;
          node.nickname = a.user_nickname ?? '';
          node.portrait = a.portrait ?? '';
          m.anchors.push(node);
        }
        out.push(m);
      }
    }
    return out;
  }

  /** 依次尝试各可用域名请求（域名会轮换，全部失败则抛错） */
  private static async getJson(path: string): Promise<string> {
    let lastErr: string = '';
    for (let i: number = 0; i < DOMAINS.length; i++) {
      const request = http.createHttp();
      try {
        const resp = await request.request(`${DOMAINS[i]}${path}`, {
          method: http.RequestMethod.GET,
          header: {
            'User-Agent': UA,
            'Accept': 'application/json',
            'version': '1.9.7',
            'api-version': '8',
            'device': '3',
            'Referer': REFERER
          },
          expectDataType: http.HttpDataType.STRING,
          connectTimeout: 8000,
          readTimeout: 10000
        });
        if (resp.responseCode === 200) {
          return resp.result as string;
        }
        lastErr = `HTTP ${resp.responseCode}`;
      } catch (e) {
        lastErr = (e as Error).message;
      } finally {
        request.destroy();
      }
    }
    throw new Error(`飞球接口请求失败: ${lastErr}`);
  }
}
