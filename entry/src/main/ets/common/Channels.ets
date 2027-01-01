/**
 * 首页频道目录（对齐虎扑官方首页频道栏，不含「AI工坊」）。
 *
 * kind 数据链路（均已实测验证）：
 * - hot：热榜榜单（m.hupu.com/hot）
 * - recommend：官方推荐流（walkingStreet，官方大卡 + 视频）
 * - nba：NBA 官方资讯流 + 赛程比分条（newsSource='nba'）
 * - news：由 newsSource 指定的官方资讯流（nba / cba / soccer）+ 历史分页
 * - topic：专区帖子流（topicId 填专区 fid，走 PC 板块分页 bbs.hupu.com/{fid}，每页约 50 条，无限上拉）；
 *   若 officialSources 非空则按官方号过滤（保留给纯官方资讯频道）
 * - schedule：赛程比分列表
 * - search：官方关键词聚合流（search2 type=posts 按关键词搜索近一周帖子，带封面图、page 分页有效，
 *   标题含关键词过滤保证内容纯净）。适用于英超/西甲/意甲/法甲/德甲/欧冠/评分/预测/年度报告等
 *   没有单一专区 fid 或官方按主题聚合的频道。
 */
export class ChannelDef {
  id: string = '';
  name: string = '';
  kind: string = '';
  topicId: number = 0;
  matchLeague: string = '';
  newsSource: string = '';
  officialSources: string = '';
  historyKeyword: string = '';
  /** kind='search' 时的搜索关键词（空则用频道 name） */
  keyword: string = '';
}

export class ChannelKind {
  static readonly HOT: string = 'hot';
  static readonly RECOMMEND: string = 'recommend';
  static readonly NBA: string = 'nba';
  static readonly SCHEDULE: string = 'schedule';
  static readonly TOPIC: string = 'topic';
  static readonly SEARCH: string = 'search';
}

/** 官方资讯源白名单：误填其它值会被丢弃，避免错配到别的频道数据 */
const NEWS_SOURCES: string[] = ['nba', 'cba', 'soccer'];

function def(id: string, name: string, kind: string, topicId: number = 0, league: string = '',
  news: string = '', officialSources: string = '', historyKeyword: string = '',
  keyword: string = ''): ChannelDef {
  const c: ChannelDef = new ChannelDef();
  c.id = id;
  c.name = name;
  c.kind = kind;
  c.topicId = topicId;
  c.matchLeague = league;
  c.newsSource = NEWS_SOURCES.indexOf(news) >= 0 ? news : '';
  c.officialSources = officialSources;
  c.historyKeyword = historyKeyword;
  c.keyword = keyword;
  return c;
}

/** 专区帖子流快捷构造（topicId = 专区 fid，走 PC 专区全量分页流） */
function zone(id: string, name: string, fid: number, league: string = ''): ChannelDef {
  return def(id, name, ChannelKind.TOPIC, fid, league, '', '', '', '');
}

/** 关键词聚合频道快捷构造（官方 search2 搜索近一周帖子，带封面图与分页） */
function kw(id: string, name: string, keyword: string = ''): ChannelDef {
  const c: ChannelDef = def(id, name, ChannelKind.SEARCH, 0, '', '', '', '', keyword.length > 0 ? keyword : name);
  return c;
}

/**
 * 官方频道顺序（对应官方「全部频道」从上到下顺序，去掉「AI工坊」）：
 * 热榜 / 推荐 / NBA / 国际足球 / 英雄联盟 / 年度报告 / 评分 / 中国篮球 / 综合体育 / 无畏契约 / 影视娱乐 /
 * 恋爱 / 自制 / 中国足球 / 王者荣耀 / 汽车 / 乒乓球 / CS2 / 动漫 / 绝地求生 / 游戏 / 和平精英 / 预测 /
 * 游戏中心 / 选秀日 / 主队资讯 / 英超 / 西甲 / 意甲 / 法甲 / 德甲 / 欧冠 / 装备 / 辩论大赛 / 三角洲行动 / 留洋球员
 */
const OFFICIAL_DEFAULTS: string[] = [
  'hot', 'recommend', 'nba',
  'intl_football', 'lol',
  'annual_report', 'score', 'cba',
  'comprehensive', 'valorant', 'movie_ent',
  'love', 'self_made', 'csl',
  'honor', 'auto', 'pingpong',
  'cs2', 'anime', 'pubg',
  'game', 'peace_elite', 'predict',
  'game_center', 'draft_day', 'team_news',
  'epl', 'laliga', 'seriea',
  'ligue1', 'bundesliga', 'ucl',
  'gear', 'debate', 'delta_force',
  'overseas'
];

const ALL_LIST: ChannelDef[] = [
  def('hot', '热榜', ChannelKind.HOT),
  def('recommend', '推荐', ChannelKind.RECOMMEND),
  // NBA：官方资讯页首屏带图 + NBA 赛程比分条，上拉用 fid=502（篮球资讯）捞官方历史
  def('nba', 'NBA', ChannelKind.NBA, 502, 'nba', 'nba', '56098302', '流言板'),
  // 国际足球：官方足球资讯源 + 足球赛程条
  def('intl_football', '国际足球', ChannelKind.TOPIC, 482, 'soccer', 'soccer', '83276249', '流言板'),

  // 英雄联盟：官方电竞资讯流（newsList tagCode=lol，带封面图/视频标识）+ 顶部 LoL 赛程条与赛事入口
  def('lol', '英雄联盟', ChannelKind.TOPIC, 85, 'lol'),
  kw('annual_report', '年度报告', '年度报告'),
  kw('score', '评分', '评分'),

  def('cba', '中国篮球', ChannelKind.TOPIC, 173, 'cba', 'cba', '56098302', 'CBA'),
  zone('comprehensive', '综合体育', 240),
  zone('valorant', '无畏契约', 803),
  zone('movie_ent', '影视娱乐', 60),

  zone('love', '恋爱', 6),
  kw('self_made', '自制', '自制'),
  zone('csl', '中国足球', 220),

  zone('honor', '王者荣耀', 88),
  zone('auto', '汽车', 278),
  zone('pingpong', '乒乓球', 246),

  zone('cs2', 'CS2', 302),
  zone('anime', '动漫', 64),
  zone('pubg', '绝地求生', 93),

  zone('game', '游戏', 86),
  zone('peace_elite', '和平精英', 115),
  kw('predict', '预测', '预测'),

  kw('game_center', '游戏中心', '游戏'),
  kw('draft_day', '选秀日', '选秀'),
  // 主队资讯：官方各主队资讯聚合（流言板资讯流，标题均以 [流言板] 开头，封面齐全）
  kw('team_news', '主队资讯', '流言板'),

  kw('epl', '英超', '英超'),
  kw('laliga', '西甲', '西甲'),
  kw('seriea', '意甲', '意甲'),

  kw('ligue1', '法甲', '法甲'),
  kw('bundesliga', '德甲', '德甲'),
  kw('ucl', '欧冠', '欧冠'),

  zone('gear', '装备', 255),
  kw('debate', '辩论大赛', '辩论大赛'),
  zone('delta_force', '三角洲行动', 848),
  zone('overseas', '留洋球员', 764),

  // ---- 以下放入「推荐频道」池供按需添加（不进默认「我的频道」，保持官方默认列表一致）----
  def('schedule', '赛程比分', ChannelKind.SCHEDULE),
  zone('walkway', '步行街', 1),
  def('bball_news', '篮球资讯', ChannelKind.TOPIC, 502, '', '', '56098302'),
  def('nba_talk', '湿乎乎', ChannelKind.TOPIC, 177, '', '', '56098302,25948'),
  zone('tennis', '网球', 245),
  zone('digital', '数码', 294),
  zone('f1', 'F1', 241),
  zone('history', '历史', 12)
];

/**
 * 旧版持久化「末次停留栏目 id」→ 新目录 id 的映射（用于平滑迁移上次停留频道）。
 */
const LEGACY_ACTIVE_MAP: Map<string, string> = new Map<string, string>([
  ['movie', 'movie_ent'],
  ['star', 'movie_ent'],
  ['equipment', 'gear'],
  ['acg', 'anime'],
  ['pubg', 'peace_elite'],
  ['pingpong', 'pingpong'],
  ['love', 'love'],
  ['auto', 'auto'],
  ['comprehensive', 'comprehensive'],
  ['valorant', 'valorant'],
  ['honor', 'honor'],
  ['game', 'game'],
  ['csl', 'csl'],
  ['nba', 'nba'],
  ['intl_football', 'intl_football'],
  ['cba', 'cba'],
  ['hot', 'hot'],
  ['recommend', 'recommend'],
  ['schedule', 'schedule']
]);

export class ChannelCatalog {
  /** 全部可选频道（前 36 个官方默认 + 末尾推荐补充池） */
  static all(): ChannelDef[] {
    return ALL_LIST;
  }

  /** 默认「我的频道」：官方同序列（36 个，不含 AI工坊） */
  static defaults(): string[] {
    return OFFICIAL_DEFAULTS.slice();
  }

  /** 按 id 查找（找不到时回退到热榜） */
  static find(id: string): ChannelDef {
    for (const c of ALL_LIST) {
      if (c.id === id) {
        return c;
      }
    }
    return ALL_LIST[0];
  }

  /** 判断 id 是否在频道目录中 */
  static has(id: string): boolean {
    for (const c of ALL_LIST) {
      if (c.id === id) {
        return true;
      }
    }
    return false;
  }

  /** 旧版末次栏目 id 迁移为新 id（无效则回落推荐） */
  static migrateActiveId(oldId: string): string {
    if (ChannelCatalog.has(oldId)) {
      // 旧版 pubg 是「和平精英」，新版 pubg 是「绝地求生」，优先走映射表避免串频道
      if (oldId !== 'pubg') {
        return oldId;
      }
    }
    const mapped: string | undefined = LEGACY_ACTIVE_MAP.get(oldId);
    if (mapped !== undefined && ChannelCatalog.has(mapped)) {
      return mapped;
    }
    return 'recommend';
  }

  /** 过滤未知 id 与重复 id */
  static sanitize(ids: string[]): string[] {
    const result: string[] = [];
    for (const id of ids) {
      if (ChannelCatalog.has(id) && result.indexOf(id) < 0) {
        result.push(id);
      }
    }
    return result;
  }
}
