import Foundation
import MapKit
import Testing
@testable import Romy

@MainActor
struct WishEvidenceTests {
    private let origin = ProposalPlace(name: "今", latitude: 35, longitude: 135)

    private func shop(_ name: String, north: Double, website: Bool = true) -> ProposalPlace {
        ProposalPlace(name: name, latitude: 35 + north, longitude: 135,
                      website: website ? URL(string: "https://\(north).example.jp/") : nil)
    }

    private func written(_ phrase: String?) -> WishEvidence {
        WishEvidence(status: "written", phrase: phrase, url: "https://cafe.example.jp/menu")
    }

    private func model(
        note: String = "抹茶のスイーツ", query: String? = "抹茶のスイーツ", shops: [ProposalPlace],
        states: Set<ActionState> = [.wantSit], allowed: @escaping () -> Bool = { true },
        wish: @escaping (ProposalPlace, String, UUID) async -> WishEvidence?
    ) -> ActionSceneModel {
        ActionSceneModel(
            request: SceneRequest(id: UUID(), plans: [], states: states, strength: nil, freeDay: 1, note: note),
            routes: SceneRoutes { from, to in
                SceneRoute(minutes: max(1, Int(from.meters(to: to) / 80)), polyline: MKPolyline())
            },
            search: { $0.text == ActionScene.lockerChip.query ? [] : shops },
            ai: SceneAI(interpret: { _, _ in ScenePreferences(query: query) }, hours: { _, _, _ in nil }, wish: wish),
            wishAllowed: allowed
        )
    }

    @Test(arguments: [
        ("抹茶のスイーツ", "抹茶"), ("抹茶スイーツ", "抹茶"), ("抹茶パフェ", "抹茶パフェ"), ("おいしいパンケーキのお店", "パンケーキ"),
        ("魚料理", "魚料理"), ("スイーツ", nil), ("甘いもの", nil), ("カフェ", nil), ("パン屋", nil), ("", nil)
    ] as [(String, String?)])
    func takesOnlyTheItemOutOfTheWish(query: String, expected: String?) {
        #expect(WishItem.item(in: query) == expected)
    }

    @Test func confirmedShopsComeFirstAndUnconfirmedOnesStayBelow() async throws {
        let near = shop("近い店", north: 0.0005), middle = shop("中間の店", north: 0.001), far = shop("少し遠い店", north: 0.002)
        let model = model(shops: [near, middle, far]) { place, _, _ in
            place.name == far.name ? written("抹茶パフェ") : WishEvidence(status: "unknown", phrase: nil, url: nil)
        }
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(model.ways.map { $0.way.seatPlace?.name } == ["少し遠い店", "近い店", "中間の店"])
        #expect(model.wish(for: model.ways[0]) == .written(name: "抹茶パフェ", source: URL(string: "https://cafe.example.jp/menu")))
        #expect(model.wish(for: model.ways[1]) == .unconfirmed(item: "抹茶", wasRead: true))
        #expect(model.wishProgress == nil)
    }

    @Test func sendsOnlyTheItemAndReadsNoMoreThanFivePages() async {
        var asked: [String] = []
        let shops = (1...8).map { shop("店\($0)", north: Double($0) * 0.0003, website: $0 != 1) }
        let model = model(shops: shops) { place, item, _ in
            asked.append(place.name)
            #expect(item == "抹茶")
            return written(nil)
        }
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(Set(asked) == ["店2", "店3", "店4", "店5", "店6"])
        // 同じ店のページは、探し直しても読み直さない。
        await model.refresh(origin: origin, nowMinutes: 841, usesPlanPlace: false)
        #expect(asked.count == 5)
        #expect(SceneAI.wishFields(shops[1], item: "抹茶").map { Set($0.keys) } == ["operation", "name", "word", "website"])
        #expect(SceneAI.wishFields(shops[0], item: "抹茶") == nil)
    }

    @Test func nothingIsSentWithoutConsentOrWithoutAnItem() async {
        var asked = 0
        let shops = [shop("店", north: 0.0005)]
        let declined = model(shops: shops, allowed: { false }) { _, _, _ in asked += 1; return nil }
        await declined.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(declined.wish(for: declined.ways[0]) == .unconfirmed(item: "抹茶", wasRead: false))
        let general = model(note: "カフェ", query: "カフェ", shops: shops) { _, _, _ in asked += 1; return nil }
        await general.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(general.wish(for: general.ways[0]) == nil)
        #expect(asked == 0)
    }

    @Test func aPageThatCannotBeReadIsUnconfirmedNotMissing() async {
        let model = model(shops: [shop("店", north: 0.0005)]) { _, _, _ in nil }
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(model.wish(for: model.ways[0]) == .unconfirmed(item: "抹茶", wasRead: false))
        // 出典を開けない答えは根拠にしない。
        #expect(!WishEvidence(status: "written", phrase: "抹茶", url: nil).isWritten)
    }
}
