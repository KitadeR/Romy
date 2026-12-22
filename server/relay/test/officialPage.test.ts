import { describe, expect, it, vi } from "vitest";
import { officialPages, openableSite, pageText, shopLinks } from "../src/officialPage";

const name = "駅前喫茶 中央口店", address = "京都市下京区公開町1-1";
const site = "https://cafe.example.jp/";
const html = (title: string, body: string) => `<html><head><title>${title}</title></head><body>${body}</body></html>`;
type Reply = { body?: string | Uint8Array; status?: number; type?: string; location?: string };
function web(pages: Record<string, Reply>) {
  const send = vi.fn(async (input: RequestInfo | URL) => {
    const page = pages[String(input)];
    if (!page) return new Response("", { status: 404 });
    const headers: Record<string, string> = { "Content-Type": page.type ?? "text/html; charset=utf-8" };
    if (page.location) headers.Location = page.location;
    return new Response(page.status && page.status >= 300 && page.status < 400 ? null : page.body ?? "", { status: page.status ?? 200, headers });
  });
  return { send, read: officialPages(send as unknown as typeof fetch) };
}

describe("開いてよいURL", () => {
  it.each(["https://cafe.example.jp/", "http://cafe.example.jp/shop?id=1", "https://cafe.example.jp:443/", "https://日本語.jp/"])("%sは開く", url => {
    expect(openableSite(url)).not.toBeNull();
  });
  it.each(["ftp://cafe.example.jp/", "file:///etc/passwd", "https://user:pass@cafe.example.jp/", "https://cafe.example.jp:8443/",
    "http://localhost/", "http://127.0.0.1/", "http://2130706433/", "http://0x7f.1/", "http://169.254.169.254/latest", "http://[::1]/",
    "http://printer.local/", "http://db.internal/", "http://intranet/", "https://tabelog.com/kyoto/", "https://www.yelp.com/biz/a", "なし",
    "https://cafe.example.jp/" + "a".repeat(500)])("%sは開かない", url => {
    expect(openableSite(url)).toBeNull();
  });
});

describe("公式ページの読み取り", () => {
  it("営業時間の前後だけを、店名と時刻の対応を保って返す", async () => {
    const { read, send } = web({ [site]: { body: html("駅前喫茶\n – 公式",
      `<script>var a="9:00〜10:00"</script><p>${"昔話".repeat(3000)}</p><h2>中央口店</h2><p>営業時間&nbsp;7:00～21:00</p><p>定休日：水曜日</p>`) } });
    const [page] = await read(site, name, address);
    expect(page.snippet).toContain("中央口店\n営業時間 7:00~21:00\n定休日:水曜日");
    expect(page.title).toBe("駅前喫茶 – 公式");
    expect(page.snippet).not.toContain("9:00");
    expect(page.snippet.length).toBeLessThan(1000);
    expect(send).toHaveBeenCalledTimes(1);
  });
  it("別の店だけの時刻や、問い合わせの受付時間は返さない", async () => {
    expect(await web({ [site]: { body: html("駅前喫茶", "<h2>西店</h2>営業時間 7:00〜21:00") } }).read(site, name, address)).toEqual([]);
    expect(await web({ [site]: { body: html(name, "お問い合わせ（受付時間:平日 9:30〜17:00）") } }).read(site, name, address)).toEqual([]);
    expect(await web({ [site]: { body: html(name, "駅の11番出口 利用時間 7:00〜22:00") } }).read(site, name, address)).toEqual([]);
  });
  it("店名の末尾が地名だけのときは、同じ地名の催しの時刻を店の時刻にしない", async () => {
    const event = "【会場】JR京都駅西口 【営業時間】9:30〜21:00";
    expect(await web({ [site]: { body: html("駅弁大会", event) } }).read(site, "駅前カフェ 京都", address)).toEqual([]);
    expect(await web({ [site]: { body: html("店舗一覧", "駅前カフェ 京都 7:00〜20:00") } }).read(site, "駅前カフェ 京都", address)).toHaveLength(1);
  });
  it("休業だけの案内は、ページが指定店舗のものなら返す", async () => {
    expect(await web({ [site]: { body: html(name, "定休日 火曜日") } }).read(site, name, address)).toHaveLength(1);
    expect(await web({ [site]: { body: html("駅前喫茶", "西店は12月22日(火)休業") } }).read(site, name, address)).toEqual([]);
  });
  it("時刻がなければ、同じサイトの店舗案内を1段だけ読む", async () => {
    const { read, send } = web({
      [site]: { body: html("駅前喫茶", `<a href="/news">お知らせ</a><a href="/shops/">店舗一覧</a><a href="https://other.example.jp/shop">店舗</a>`) },
      [site + "shops/"]: { body: html("店舗一覧", "<h3>中央口店</h3>7:00〜21:00<a href='/shops/deep'>店舗</a>") },
    });
    expect((await read(site, name, address)).map(page => page.url)).toEqual([site + "shops/"]);
    expect(send.mock.calls.map(call => String(call[0]))).toEqual([site, site + "shops/"]);
  });
  it("トップが休業の案内だけなら、時刻のあるページも読んで両方返す", async () => {
    const { read } = web({
      [site]: { body: html(name, `定休日 月曜日<a href="/shop/">店舗情報</a>`) },
      [site + "shop/"]: { body: html(name, "営業時間 10:00〜18:30") },
    });
    expect((await read(site, name, address)).map(page => page.url)).toEqual([site, site + "shop/"]);
  });
  it("転送先も確かめ、内部の宛先や予約サイトへは進まない", async () => {
    const moved = web({ [site]: { status: 301, location: "/ja/" }, [site + "ja/"]: { body: html(name, "7:00〜21:00") } });
    expect((await moved.read(site, name, address))[0].url).toBe(site + "ja/");
    for (const location of ["http://127.0.0.1/", "http://169.254.169.254/", "https://tabelog.com/a"]) {
      const { read, send } = web({ [site]: { status: 302, location } });
      expect(await read(site, name, address)).toEqual([]);
      expect(send).toHaveBeenCalledTimes(1);
    }
    const loop = web({ [site]: { status: 302, location: site } });
    expect(await loop.read(site, name, address)).toEqual([]);
    expect(loop.send).toHaveBeenCalledTimes(5);
  });
  it("HTML以外・拒否・接続の失敗は空にする", async () => {
    expect(await web({ [site]: { type: "application/pdf", body: "7:00〜21:00" } }).read(site, name, address)).toEqual([]);
    expect(await web({ [site]: { status: 403 } }).read(site, name, address)).toEqual([]);
    expect(await officialPages(async () => { throw new TypeError("network"); })(site, name, address)).toEqual([]);
  });
  it("Shift_JISのページを読む", async () => {
    // 「営業」+ 時刻
    const body = new Uint8Array([...new TextEncoder().encode(`<title>Cafe A</title>`), 0x89, 0x63, 0x8b, 0xc6, ...new TextEncoder().encode(" 7:00-21:00")]);
    const [page] = await web({ [site]: { type: "text/html; charset=Shift_JIS", body } }).read(site, "Cafe A", address);
    expect(page.snippet).toContain("営業 7:00-21:00");
  });
});

it("閉じていないscriptの後ろは読まず、文字参照を戻す", () => {
  expect(pageText("A&amp;B &#12316; &#x301C;<br>C<script>7:00")).toBe("A&B 〜 〜\nC");
});
it("支店名のあるリンクを先に選び、画像やPDFは除く", () => {
  const links = shopLinks(`<a href="/access">アクセス</a><a class="x" href='/s/1'><b>中央口店</b></a><a href="/shop.pdf">店舗</a><a href="/news/1">中央口店の営業時間</a>`, new URL(site), name);
  expect(links.map(link => link.pathname)).toEqual(["/s/1", "/access"]);
});
it.each([["閉じていないタグ", "<a".repeat(200_000)], ["閉じていないリンク", "<a href='".repeat(80_000)], ["閉じていないコメント", "<!--".repeat(150_000)]])(
  "%sが大量にあっても、すぐに終わる", (_, broken) => {
    const started = performance.now();
    pageText(broken);
    shopLinks(broken, new URL(site), name);
    expect(performance.now() - started).toBeLessThan(1_000);
  });
