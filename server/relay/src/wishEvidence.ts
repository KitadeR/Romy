import { openPage, openableSite, pageText, pageTitle, siteLinks, type Opened } from "./officialPage";
import { normalize } from "./verdict";

/** 希望の品が、店の公式ページに書かれていたか。書かれていないことは「無い」ではなく未確認として返す。 */
export interface Wish {
  status: "written" | "unknown";
  /** ページに書かれていた品の名前（「抹茶パフェ」）。長い文の一部なら付けない。 */
  phrase?: string;
  url?: string;
}
export type WishPages = (website: string, name: string, word: string) => Promise<Wish>;

const PHRASE_LENGTH = 20;
/** 助詞や述語があれば品の名前ではなく文とみなす。「はちみつ」などの名前も外れるが、希望の語だけを見せれば足りる。 */
const sentence = /[はがをに]|です|ます|ある|する|した|から|まで|より|ください/;
/** 出していない品の案内を、あるという根拠にしない。 */
const notServed = /終了|休止|品切|品切れ|売り切|売切|完売|ありません|ございません|取り扱って(?:い)?ません|提供して(?:い)?ません|除く/;

/** 店のURLを開き、書かれていなければ同じサイトのメニューらしいページを1段だけ読む。 */
export function wishPages(send: typeof fetch = fetch): WishPages {
  return async (website, name, word) => {
    const start = openableSite(website);
    if (!start) return { status: "unknown" };
    const top = await openPage(send, start, 6_000);
    if (!top) return { status: "unknown" };
    const home = isAbout(pageTitle(top.html), name);
    const first = home ? written(top, word) : null;
    if (first?.phrase) return first;
    const pages = await Promise.all(menuLinks(top, word).map((url) => openPage(send, url, 4_000)));
    const others = pages.flatMap((page) =>
      (page && (home || isAbout(pageTitle(page.html), name)) && written(page, word)) || []);
    return others.find((wish) => wish.phrase) ?? first ?? others[0] ?? { status: "unknown" };
  };
}

/**
 * 地図のURLが商業施設の入口を指すことがあり、そこに書かれた別の店の品を拾ってしまう。
 * ページのタイトルに店名があるときだけ、その店のページとして読む。
 */
export function isAbout(title: string, name: string): boolean {
  const shop = normalize(name);
  const brand = normalize(name.trim().split(/\s+/)[0]);
  if (brand.length >= 2 && normalize(title).includes(brand)) return true;
  return title.split(/[|｜:：/–—\-\s]+/).map(normalize).some((part) => part.length >= 3 && shop.startsWith(part));
}

function menuLinks(page: Opened, word: string): URL[] {
  return siteLinks(page.html, page.url, (label, path) =>
    (wordPattern(word).test(label.normalize("NFKC")) ? 10 : 0)
      + (/メニュー|お品書き|品書|menu/i.test(label) ? 5 : 0)
      + (/menu|food|drink|sweets|dessert/i.test(path) ? 3 : 0)
      + (/フード|ドリンク|スイーツ|甘味|デザート|商品/.test(label) ? 2 : 0));
}

function written(page: Opened, word: string): Wish | null {
  // お知らせへのリンクの文字は、終わった催しの品のことがあるので読まない。
  // メニューが画像だけの店があるため、画像の説明文は読む。
  const html = page.html.replace(/<a\s[^<>]{0,2000}\/(?:news|press|blog|topics|recruit)[^<>]{0,2000}>[\s\S]{0,2000}?<\/a>/gi, "\n").replace(/<img\s([^<>]{1,2000})>/gi, (_, attributes: string) =>
    `<p>${/(?:^|\s)alt\s*=\s*(?:"([^"<>]{0,200})"|'([^'<>]{0,200})')/i.exec(attributes)?.slice(1).find(Boolean) ?? ""}</p>`);
  let found = false, plain: string | undefined;
  for (const line of pageText(html).normalize("NFKC").split("\n")) {
    if (notServed.test(line)) continue;
    for (const match of line.matchAll(wordPattern(word))) {
      found = true;
      const phrase = itemName(line, match.index, match[0].length);
      if (phrase && phrase.length > match[0].length) return { status: "written", phrase, url: page.url.href };
      plain ??= phrase;
    }
  }
  return found ? { status: "written", phrase: plain, url: page.url.href } : null;
}

/** 「パン」で「ジャパン」、「アイス」で「アイスコーヒー」を拾わないよう、カタカナ・英字は語の切れ目を見る。 */
function wordPattern(word: string): RegExp {
  const text = word.normalize("NFKC").trim();
  const escaped = text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const kana = "[ァ-ヺー]";
  if (/^[ァ-ヺー]+$/.test(text)) {
    return new RegExp(`${text.length <= 2 ? `(?<!${kana})` : ""}${escaped}(?!${kana})`, "g");
  }
  if (/^[a-z]+$/i.test(text)) return new RegExp(`(?<![a-z])${escaped}(?![a-z])`, "gi");
  return new RegExp(escaped, "gi");
}

/** 値段や句読点までを品の名前とみなす。長いものは説明文なので名前として見せない。 */
function itemName(line: string, start: number, length: number): string | undefined {
  const edge = /[\s、。,.・/|「」『』()[\]【】<>《》¥:;!?~〜★☆●■◆※…"'“”]/;
  let from = start, to = start + length;
  while (from > 0 && !edge.test(line[from - 1])) from--;
  while (to < line.length && !edge.test(line[to]) && !/\d/.test(line[to])) to++;
  const phrase = line.slice(from, to);
  return phrase.length <= PHRASE_LENGTH && !sentence.test(phrase) ? phrase : undefined;
}
