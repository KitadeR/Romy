import { branchName, hoursCandidates, hoursExcerpt } from "./hoursEvidence";
import { isNeverOfficial } from "./official";
import type { Page } from "./searchReader";
import { normalize } from "./verdict";

const PAGE_BYTES = 800_000;
const REDIRECTS = 4;
const SUBPAGES = 3;

/** 店の公式ページのうち、指定店舗の営業時間か休業の案内がある部分だけを返す。見つからなければ空。 */
export type OfficialPages = (website: string, name: string, address: string) => Promise<Page[]>;

/**
 * 開いてよいURLだけを通す。URLはアプリの外から来る値なので、内部の宛先・IPアドレス・認証情報つき・
 * 特別なポートは開かない。予約サイトや口コミは店の公式ページではないので読まない。
 */
export function openableSite(value: string): URL | null {
  if (value.length > 500) return null;
  let url: URL;
  try { url = new URL(value); } catch { return null; }
  if (!["https:", "http:"].includes(url.protocol) || url.username || url.password || url.port) return null;
  const host = url.hostname.toLowerCase().replace(/\.$/, "");
  // 末尾が英字のドメイン名だけを許す。IPv4（数字表記は標準形にそろう）とIPv6、localhostはここで外れる。
  if (!/^(?:[a-z0-9_-]+\.)+(?:[a-z]{2,}|xn--[a-z0-9-]+)$/.test(host)) return null;
  if (/\.(?:local|localhost|internal|intranet|lan|home|corp|test|example|invalid|arpa)$/.test(host)) return null;
  return isNeverOfficial(url.href) ? null : url;
}

/** 店のURLを開き、時刻がなければ同じサイトの店舗案内らしいページを1段だけ読む。 */
export function officialPages(send: typeof fetch = fetch): OfficialPages {
  return async (website, name, address) => {
    const start = openableSite(website);
    if (!start) return [];
    const top = await openPage(send, start, 8_000);
    if (!top) return [];
    const found = excerpt(top, name, address);
    // 休業の案内だけでは、営業日の時刻が分からない。時刻があるときだけここで終える。
    if (found && hoursCandidates([found]).windows.length) return [found];
    const pages = await Promise.all(shopLinks(top.html, top.url, name).map((url) => openPage(send, url, 5_000)));
    const others = pages.flatMap((page) => (page && excerpt(page, name, address)) ?? []);
    return [...(found ? [found] : []), ...others].slice(0, 3);
  };
}

export interface Opened { url: URL; html: string }

/** 失敗は「読めなかった」として扱い、呼び出し側が検索に進めるようにする。 */
export async function openPage(send: typeof fetch, start: URL, timeout: number): Promise<Opened | null> {
  const signal = AbortSignal.timeout(timeout);
  let url = start;
  try {
    for (let hop = 0; hop <= REDIRECTS; hop++) {
      const response = await send(url.href, { redirect: "manual", signal,
        headers: { Accept: "text/html", "Accept-Language": "ja", "User-Agent": "Mozilla/5.0 (compatible; hours-check)" } });
      if (response.status >= 300 && response.status < 400) {
        await response.body?.cancel();
        // 転送先も同じ基準で確かめる。最初のURLだけの確認では、内部の宛先へ転送できてしまう。
        const next = openableSite(new URL(response.headers.get("Location") ?? "", url).href);
        if (!next) return null;
        url = next;
        continue;
      }
      const type = response.headers.get("Content-Type") ?? "";
      if (!response.ok || !/html/i.test(type)) {
        await response.body?.cancel();
        return null;
      }
      return { url, html: decode(await limitedBody(response), type) };
    }
  } catch { /* 時間切れ・接続の失敗 */ }
  return null;
}

async function limitedBody(response: Response): Promise<Uint8Array> {
  const reader = response.body?.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  while (reader && size < PAGE_BYTES) {
    const { done, value } = await reader.read();
    if (done) break;
    chunks.push(value);
    size += value.length;
  }
  if (size >= PAGE_BYTES) await reader?.cancel();
  const body = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) { body.set(chunk, offset); offset += chunk.length; }
  return body;
}

/** 個人店の古いページにはShift_JISやEUC-JPがある。 */
function decode(body: Uint8Array, contentType: string): string {
  const head = contentType + new TextDecoder("windows-1252").decode(body.subarray(0, 4_000));
  const charset = /charset=["']?([\w-]+)/i.exec(head)?.[1] ?? "utf-8";
  try { return new TextDecoder(charset).decode(body); } catch { return new TextDecoder().decode(body); }
}

function excerpt(page: Opened, name: string, address: string): Page | null {
  const title = pageTitle(page.html);
  const snippet = hoursExcerpt({ url: page.url.href, title, snippet: pageText(page.html) }, name, address);
  return snippet ? { url: page.url.href, title, snippet } : null;
}

export function pageTitle(html: string): string {
  return pageText(/<title[^>]{0,200}>([^<]{0,300})/i.exec(html)?.[1] ?? "").replace(/\s+/g, " ");
}

const entities: Record<string, string> = { nbsp: " ", amp: "&", lt: "<", gt: ">", quot: '"', apos: "'",
  ndash: "–", mdash: "—", minus: "−", sim: "~", tilde: "~", middot: "・" };

/** 画面に出る文字だけにする。段落・表の区切りは改行にして、別の店の案内がつながらないようにする。 */
export function pageText(html: string): string {
  return withoutHidden(html)
    .replace(/<(?:br|hr|\/?(?:p|div|li|tr|h\d|dd|dt|section|article|table|ul|ol|dl))\b[^<>]{0,2000}>/gi, "\n")
    .replace(/<[^<>]{0,5000}>/g, " ")
    .replace(/&(?:#(\d{1,7})|#x([\da-f]{1,6})|([a-z]{2,8}));/gi, (whole, decimal, hex, name) => {
      const code = decimal ? Number(decimal) : hex ? parseInt(hex, 16) : 0;
      if (code) return code <= 0x10ffff ? String.fromCodePoint(code) : " ";
      return entities[String(name).toLowerCase()] ?? whole;
    })
    .replace(/[^\S\n]+/g, " ").replace(/ ?\n[ \n]*/g, "\n").trim();
}

function withoutHidden(html: string): string {
  const opening = /<!--|<(script|style|noscript|template)\b/gi;
  let result = "", from = 0;
  for (let match = opening.exec(html); match; match = opening.exec(html)) {
    result += html.slice(from, match.index) + " ";
    const closing = match[1] ? new RegExp(`</${match[1]}\\s*>`, "gi") : /-->/g;
    closing.lastIndex = opening.lastIndex;
    if (!closing.exec(html)) return result;
    from = opening.lastIndex = closing.lastIndex;
  }
  return result + html.slice(from);
}

/** 支店名 → 店舗・アクセス・営業時間の順に、同じサイトのリンクを選ぶ。 */
export function shopLinks(html: string, base: URL, name: string): URL[] {
  // 空白のない店名には支店名の区切りがないので、店名全体で探す。
  const branch = branchName(name) || normalize(name);
  return siteLinks(html, base, (label, path) => (normalize(label).includes(branch) ? 10 : 0)
    + (/店舗|アクセス|営業/.test(label) ? 3 : 0)
    + (/access|shop|store|info|location|about/i.test(path + label) ? 2 : 0));
}

/** 同じサイトのリンクを、点の高い順に少しだけ選ぶ。0点のものは読まない。 */
export function siteLinks(html: string, base: URL, scoring: (label: string, path: string) => number): URL[] {
  const links = new Map<string, { url: URL; score: number }>();
  const visible = withoutHidden(html);
  // タグを切り出してから属性を読む。1つの正規表現でまとめると、壊れたHTMLで処理が極端に遅くなる。
  for (const match of visible.matchAll(/<a\s([^<>]{1,2000})>/gi)) {
    const href = /(?:^|\s)href\s*=\s*["']([^"'#]{1,500})/i.exec(match[1])?.[1];
    if (!href) continue;
    let url: URL | null = null;
    try { url = openableSite(new URL(href.trim().replace(/&amp;/g, "&"), base).href); } catch { continue; }
    if (!url || url.hostname !== base.hostname) continue;
    url.hash = "";
    if (url.href === base.href || /\.(?:pdf|jpe?g|png|gif|zip)$/i.test(url.pathname)) continue;
    // お知らせには催しや別の店の時刻、終わった品が載るため読まない。
    if (/\/(?:news|press|blog|topics|recruit)/i.test(url.pathname)) continue;
    const after = visible.slice(match.index + match[0].length, match.index + match[0].length + 400);
    const label = pageText(after.split(/<\/a/i)[0]);
    const score = scoring(label, url.pathname);
    if (score > (links.get(url.href)?.score ?? 0)) links.set(url.href, { url, score });
  }
  return [...links.values()].sort((a, b) => b.score - a.score).slice(0, SUBPAGES).map((link) => link.url);
}
