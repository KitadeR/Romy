import { describe, expect, it, vi } from "vitest";
import { parseScene, runScene, type SceneDeps } from "../src/scene";
import { isAbout, wishPages } from "../src/wishEvidence";
import { MemoryStore } from "./memoryStore";

const site = "https://cafe.example.jp/", name = "駅前喫茶 中央口店";
const session = "781D55EC-250B-4C69-9B03-213BE189C6D6";
const html = (title: string, body: string) => `<html><head><title>${title}</title></head><body>${body}</body></html>`;
function web(pages: Record<string, string>) {
  const send = vi.fn(async (input: RequestInfo | URL) => {
    const body = pages[String(input)];
    return new Response(body ?? "", { status: body ? 200 : 404, headers: { "Content-Type": "text/html; charset=utf-8" } });
  });
  return { send, check: wishPages(send as unknown as typeof fetch) };
}
const onTop = (body: string, word = "抹茶", title = "駅前喫茶") => web({ [site]: html(title, body) }).check(site, name, word);

describe("希望の品が公式ページにあるか", () => {
  it("書かれている品の名前を、値段を除いて返す", async () => {
    expect(await onTop("<li>珈琲 500円</li><li>抹茶パフェ1,200円</li>")).toEqual({ status: "written", phrase: "抹茶パフェ", url: site });
    expect(await onTop("<img src='m.jpg' alt='濃い抹茶ラテ'>")).toMatchObject({ phrase: "濃い抹茶ラテ" });
  });
  it("説明文の中だけなら、文を切り取って品名にしない", async () => {
    const wish = await onTop("<p>当店では京都の契約農家から毎朝届く抹茶を使ったお菓子をお出ししています</p>");
    expect(wish).toEqual({ status: "written", phrase: undefined, url: site });
    expect(await onTop("<p>抹茶には楽しみ方がある</p><p>抹茶ラテ</p>")).toMatchObject({ phrase: "抹茶ラテ" });
  });
  it("トップになければ、同じサイトのメニューを1段だけ読む", async () => {
    const { check, send } = web({
      [site]: html("駅前喫茶", `<a href="/news/1">抹茶フェア</a><a href="/menu">メニュー</a><a href="https://other.example.jp/menu">メニュー</a>`),
      [site + "menu"]: html("メニュー", "<li>抹茶ぜんざい</li>"),
    });
    expect(await check(site, name, "抹茶")).toMatchObject({ phrase: "抹茶ぜんざい", url: site + "menu" });
    expect(send.mock.calls.map(([url]) => String(url))).not.toContain(site + "news/1");
    expect(send.mock.calls.map(([url]) => String(url))).not.toContain("https://other.example.jp/menu");
  });
  it("メニューのページだけにある品を見つける", async () => {
    const { check } = web({ [site]: html("駅前喫茶", `<a href="/menu">お品書き</a>`), [site + "menu"]: html("お品書き", "<li>抹茶ぜんざい</li>") });
    expect(await check(site, name, "抹茶")).toEqual({ status: "written", phrase: "抹茶ぜんざい", url: site + "menu" });
  });
  it("終わった品・別の語の一部・書かれていない品は未確認にする", async () => {
    for (const [body, word] of [["抹茶パフェは終了しました", "抹茶"], ["ジャパン", "パン"], ["アイスコーヒー", "アイス"], ["珈琲", "抹茶"]]) {
      expect(await onTop(`<p>${body}</p>`, word)).toEqual({ status: "unknown" });
    }
    expect(await onTop("<p>いちごのショートケーキ</p>", "ケーキ")).toMatchObject({ phrase: "いちごのショートケーキ" });
  });
  it("商業施設など、店名のないページの品は根拠にしない", async () => {
    expect(await onTop("<li>抹茶パフェ</li>", "抹茶", "駅ビル フロアガイド")).toEqual({ status: "unknown" });
    expect(isAbout("中村屋 | 公式サイト", "中村屋京都駅店")).toBe(true);
    expect(isAbout("京都 | 観光", "京都珈琲")).toBe(false);
  });
  it("開けないページは未確認にする", async () => {
    expect(await web({}).check(site, name, "抹茶")).toEqual({ status: "unknown" });
    expect(await web({}).check("http://localhost/", name, "抹茶")).toEqual({ status: "unknown" });
  });
});

describe("希望の品の入口", () => {
  const body = { operation: "wish", session, name, word: "抹茶", website: site };
  it("入力を検証する", () => {
    expect(parseScene(body)).toMatchObject({ operation: "wish", word: "抹茶", website: site });
    for (const patch of [{ word: "茶" }, { word: "あ".repeat(21) }, { website: "http://localhost/" }, { website: undefined }, { name: " " }]) {
      expect(parseScene({ ...body, ...patch })).toBeNull();
    }
  });
  it("検索の回数・費用を使わず、上限で止まり、品と店名をログに出さない", async () => {
    const log = vi.spyOn(console, "log").mockImplementation(() => {});
    try {
      const store = new MemoryStore();
      const paid = vi.fn();
      const deps = { store, search: paid, interpret: paid, takeSession: paid, now: () => new Date("2026-12-23T03:00:00Z"),
        limits: { deviceDaily: 1, globalUSD: 0, reserveUSD: 1 }, wish: async () => ({ status: "written", phrase: "抹茶パフェ", url: site }),
      } as unknown as SceneDeps;
      const request = parseScene(body)!;
      for (let count = 0; count < 100; count++) expect((await runScene(request, "deviceAAAA", deps)).wish?.status).toBe("written");
      expect(await runScene(request, "deviceAAAA", deps)).toEqual({ reason: "limit" });
      expect(await store.takeSearch("deviceAAAA", "2026-12-23", 1)).toBe(true);
      expect(paid).not.toHaveBeenCalled();
      expect(JSON.stringify(log.mock.calls)).not.toMatch(/抹茶|喫茶|example/);
    } finally { log.mockRestore(); }
  });
});
