import { ReplyTextSeg } from '../model/Models';

/** 官方表情条目：提交文本代号 code，同时内置本地原图用于面板与自家回复即时显示 */
export class HupuEmojiItem {
  code: string = '';
  label: string = '';
  src: string = '';
  rawfile: string = '';
}

/**
 * 虎扑官方 28 款黄脸/哈士奇经典表情（逆向自官方 PC 前端 [tid] bundle 内置映射表 ab）。
 * 服务端原生支持 [代号] 文本形式存储，官方 PC 前端渲染时按此表替换为 <img class="hupu-custom-emoji">。
 */
const EMOJI_TABLE: string[][] = [
  ['[tui]', 'tui', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/tui.c832d016.png', 'emojis/hupu_emoji_01.png'],
  ['[你再骂]', '你再骂', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/nizaima.a913ca60.png', 'emojis/hupu_emoji_02.png'],
  ['[再见]', '再见', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/zaijian.9b403543.png', 'emojis/hupu_emoji_03.png'],
  ['[加油]', '加油', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/jiayou.819649f1.png', 'emojis/hupu_emoji_04.png'],
  ['[叹气]', '叹气', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/tanqi.38857b17.png', 'emojis/hupu_emoji_05.png'],
  ['[吃瓜]', '吃瓜', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/chigua.7de62dcf.png', 'emojis/hupu_emoji_06.png'],
  ['[大哭]', '大哭', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/daku.c02bef34.png', 'emojis/hupu_emoji_07.png'],
  ['[大笑]', '大笑', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/daxiao.cb297feb.png', 'emojis/hupu_emoji_08.png'],
  ['[奸笑]', '奸笑', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/jianxiao.e84d3f1d.png', 'emojis/hupu_emoji_09.png'],
  ['[姚明笑]', '姚明笑', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/yaomingxiao.d04ebfbb.png', 'emojis/hupu_emoji_10.png'],
  ['[害羞]', '害羞', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/haixiu.46f1ed4e.png', 'emojis/hupu_emoji_11.png'],
  ['[强]', '强', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/qiang.cb7a5693.png', 'emojis/hupu_emoji_12.png'],
  ['[得意]', '得意', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/deyi.f3cb2419.png', 'emojis/hupu_emoji_13.png'],
  ['[微笑]', '微笑', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/weixiao.d04e5f83.png', 'emojis/hupu_emoji_14.png'],
  ['[惊讶]', '惊讶', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/jingya.3ea1b7ff.png', 'emojis/hupu_emoji_15.png'],
  ['[愣住]', '愣住', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/lengzhu.6c7d50e3.png', 'emojis/hupu_emoji_16.png'],
  ['[抓狂]', '抓狂', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/zhuakuang.5399ba49.png', 'emojis/hupu_emoji_17.png'],
  ['[抠鼻]', '抠鼻', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/koubi.97280d87.png', 'emojis/hupu_emoji_18.png'],
  ['[捂脸]', '捂脸', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/wulian.5b2ddda2.png', 'emojis/hupu_emoji_19.png'],
  ['[擦汗]', '擦汗', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/cahan.24853554.png', 'emojis/hupu_emoji_20.png'],
  ['[狗头]', '狗头', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/goutou.ab8c2b60.png', 'emojis/hupu_emoji_21.png'],
  ['[生气]', '生气', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/shengqi.53ad429e.png', 'emojis/hupu_emoji_22.png'],
  ['[白眼]', '白眼', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/baiyan.1bb967ac.png', 'emojis/hupu_emoji_23.png'],
  ['[破防]', '破防', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/pofang.1d8ae6dc.png', 'emojis/hupu_emoji_24.png'],
  ['[祈祷]', '祈祷', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/qidao.48d02c3a.png', 'emojis/hupu_emoji_25.png'],
  ['[裂开]', '裂开', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/liekai.0eb895f5.png', 'emojis/hupu_emoji_26.png'],
  ['[问号脸]', '问号脸', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/wenhaolian.252fbba2.png', 'emojis/hupu_emoji_27.png'],
  ['[鼓掌]', '鼓掌', 'https://w1.hoopchina.com.cn/games/static/bbs-pc-web//_next/static/media/guzhang.a0139ea3.png', 'emojis/hupu_emoji_28.png'],
];

export const HUPU_EMOJIS: HupuEmojiItem[] = EMOJI_TABLE.map((row: string[]): HupuEmojiItem => {
  const item: HupuEmojiItem = new HupuEmojiItem();
  item.code = row[0];
  item.label = row[1];
  item.src = row[2];
  item.rawfile = row[3];
  return item;
});

const CODE_MAP: Map<string, HupuEmojiItem> = new Map();
const SRC_MAP: Map<string, HupuEmojiItem> = new Map();
for (const item of HUPU_EMOJIS) {
  CODE_MAP.set(item.code, item);
  SRC_MAP.set(normalizeUrl(item.src), item);
}

function normalizeUrl(u: string): string {
  let s: string = u;
  if (s.startsWith('//')) {
    s = `https:${s}`;
  }
  s = s.replace('bbs-pc-web//', 'bbs-pc-web/');
  const q: number = s.indexOf('?');
  if (q >= 0) {
    s = s.substring(0, q);
  }
  return s;
}

export function findEmojiByCode(code: string): HupuEmojiItem | null {
  let k: string = code.trim();
  if (!k.startsWith('[')) {
    k = `[${k}]`;
  }
  return CODE_MAP.get(k) ?? null;
}

/** 回复富文本解析结果 */
export class ReplyRichParsed {
  segs: ReplyTextSeg[] = [];
  images: string[] = [];
  plainText: string = '';
  video: string = '';
  videoCover: string = '';
}

function decodeEntities(s: string): string {
  return s
    .replace(/&nbsp;/g, ' ')
    .replace(/&lt;/g, '<')
    .replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"')
    .replace(/&#39;/g, "'")
    .replace(/&amp;/g, '&');
}

function textToSegs(text: string, out: ReplyTextSeg[]): void {
  if (text.length === 0) {
    return;
  }
  const re: RegExp = /\[([^\]]{1,10})\]/g;
  let last: number = 0;
  let m: RegExpExecArray | null = re.exec(text);
  while (m !== null) {
    const em: HupuEmojiItem | null = findEmojiByCode(m[1]);
    if (em !== null) {
      if (m.index > last) {
        pushTextSeg(text.substring(last, m.index), out);
      }
      pushEmojiSeg(em, out);
      last = m.index + m[0].length;
    }
    m = re.exec(text);
  }
  if (last < text.length) {
    pushTextSeg(text.substring(last), out);
  }
}

function pushTextSeg(t: string, out: ReplyTextSeg[]): void {
  if (t.length === 0) {
    return;
  }
  const last: ReplyTextSeg | undefined = out.length > 0 ? out[out.length - 1] : undefined;
  if (last !== undefined && last.kind === 0) {
    last.text += t;
  } else {
    const seg: ReplyTextSeg = new ReplyTextSeg();
    seg.kind = 0;
    seg.text = t;
    out.push(seg);
  }
}

function pushEmojiSeg(em: HupuEmojiItem, out: ReplyTextSeg[]): void {
  const seg: ReplyTextSeg = new ReplyTextSeg();
  seg.kind = 1;
  seg.text = em.code;
  seg.url = em.src;
  seg.rawfile = em.rawfile;
  seg.iconSize = 24;
  out.push(seg);
}

function attrOf(tag: string, name: string): string {
  const m: RegExpMatchArray | null = tag.match(new RegExp(`${name}="([^"]*)"`, 'i'));
  return m !== null ? m[1] : '';
}

function htmlChunkToText(html: string): string {
  let s: string = html;
  s = s.replace(/<br\s*\/?>/gi, '\n');
  s = s.replace(/<\/p>\s*<p[^>]*>/gi, '\n');
  s = s.replace(/<\/div>\s*<div[^>]*>/gi, '\n');
  s = s.replace(/<[^>]+>/g, '');
  s = decodeEntities(s);
  s = s.replace(/\u00a0/g, ' ');
  s = s.replace(/\n{3,}/g, '\n\n');
  return s;
}

/**
 * 解析楼层原始 HTML：
 * - 官方内联表情（<img data-type="hupu-emoji"> / class="hupu-custom-emoji" / 已知 28 款 URL）与文本 [代号] → 内联表情分段
 * - 普通图片 → 排在正文下方的大图列表（不再把表情放大成大图）
 * - <video src="..."> → 提取为楼层视频
 */
export function parseReplyRich(rawHtml: string): ReplyRichParsed {
  const res: ReplyRichParsed = new ReplyRichParsed();
  if (!rawHtml || rawHtml.length === 0) {
    return res;
  }
  let s: string = rawHtml;

  // 提取 <video> 标签里的视频地址（兜底，PC 通常走顶层 video 字段）
  const vMatch: RegExpMatchArray | null = s.match(/<video\b[^>]*\bsrc="([^"]+)"/i);
  if (vMatch !== null && vMatch[1].startsWith('http')) {
    res.video = vMatch[1];
    const tagMatch: RegExpMatchArray | null = s.match(/<video\b[^>]*>/i);
    if (tagMatch !== null) {
      res.videoCover = attrOf(tagMatch[0], 'poster') || attrOf(tagMatch[0], 'data-cover') || attrOf(tagMatch[0], 'data-preview');
    }
    s = s.replace(/<video\b[^>]*>[\s\S]*?<\/video>/gi, ' ');
    s = s.replace(/<video\b[^>]*\/?>/gi, ' ');
  }

  // 按 <img> 标签切分，保证表情与文字保持原有前后顺序
  const imgRe: RegExp = /<img\b[^>]*\/?>/gi;
  let lastIdx: number = 0;
  let m: RegExpExecArray | null = imgRe.exec(s);
  while (m !== null) {
    const before: string = htmlChunkToText(s.substring(lastIdx, m.index));
    textToSegs(before, res.segs);

    const tag: string = m[0];
    let src: string = attrOf(tag, 'src') || attrOf(tag, 'data-src');
    if (src.startsWith('//')) {
      src = `https:${src}`;
    }
    const typeAttr: string = attrOf(tag, 'data-type').toLowerCase();
    const clsAttr: string = attrOf(tag, 'class').toLowerCase();
    const baseUrl: string = normalizeUrl(src);
    const knownEm: HupuEmojiItem | undefined = SRC_MAP.get(baseUrl);
    const isEmoji: boolean = typeAttr === 'hupu-emoji' || clsAttr.indexOf('emoji') >= 0 || knownEm !== undefined;

    if (isEmoji && src.length > 0) {
      if (knownEm !== undefined) {
        pushEmojiSeg(knownEm, res.segs);
      } else {
        const seg: ReplyTextSeg = new ReplyTextSeg();
        seg.kind = 1;
        seg.url = baseUrl;
        seg.iconSize = 26;
        res.segs.push(seg);
      }
    } else if (src.startsWith('http') && res.images.indexOf(src) < 0) {
      res.images.push(src);
    }
    lastIdx = m.index + m[0].length;
    m = imgRe.exec(s);
  }
  const tail: string = htmlChunkToText(s.substring(lastIdx));
  textToSegs(tail, res.segs);

  // 去掉首尾纯空白文本段与首尾多余换行
  while (res.segs.length > 0 && res.segs[0].kind === 0 && res.segs[0].text.trim().length === 0) {
    res.segs.shift();
  }
  while (res.segs.length > 0 && res.segs[res.segs.length - 1].kind === 0 &&
    res.segs[res.segs.length - 1].text.trim().length === 0) {
    res.segs.pop();
  }
  if (res.segs.length > 0 && res.segs[0].kind === 0) {
    res.segs[0].text = res.segs[0].text.replace(/^\n+/, '');
  }
  if (res.segs.length > 0 && res.segs[res.segs.length - 1].kind === 0) {
    const last: ReplyTextSeg = res.segs[res.segs.length - 1];
    last.text = last.text.replace(/\s+$/, '');
  }

  let plain: string = '';
  for (const seg of res.segs) {
    plain += seg.kind === 0 ? seg.text : seg.text;
  }
  res.plainText = plain.trim();
  return res;
}

function escapeHtmlText(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');
}

/**
 * 构造官方回复提交 HTML：
 * 文本转义换行（保留 [代号] 表情代码，服务端/官方前端原生识别）+ 末尾拼接 <img src="..."/>（对齐官方 compact editor）。
 */
export function buildReplyContentHtml(text: string, images: string[]): string {
  const t: string = text.trim();
  let html: string = '';
  if (t.length > 0) {
    const esc: string = escapeHtmlText(t).replace(/\n/g, '<br>');
    html = `<p>${esc}</p>`;
  }
  for (const url of images) {
    html += `<p><img src="${url}" /></p>`;
  }
  return html;
}
