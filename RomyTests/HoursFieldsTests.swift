import Foundation
import Testing
@testable import Romy

@MainActor
struct HoursFieldsTests {
    private let date = Date(timeIntervalSince1970: 1_797_951_600) // 2026-12-22 15:00 UTC（日本は23日0時）
    private let japan = TimeZone(identifier: "Asia/Tokyo")!

    @Test func sendsTheShopSiteWhenTheMapHasOne() {
        let place = ProposalPlace(
            name: "喫茶店", latitude: 35, longitude: 135, website: URL(string: "https://cafe.example.jp/shop?id=1")
        )
        #expect(SceneAI.hoursFields(place, address: "京都市1-1", date: date, timeZone: japan) == [
            "operation": "hours", "name": "喫茶店", "address": "京都市1-1", "date": "2026-12-23",
            "timeZone": "Asia/Tokyo", "website": "https://cafe.example.jp/shop?id=1"
        ])
    }

    @Test func leavesTheSiteOutWhenTheMapHasNone() {
        let place = ProposalPlace(name: "喫茶店", latitude: 35, longitude: 135)
        #expect(SceneAI.hoursFields(place, address: "京都市1-1", date: date, timeZone: japan)["website"] == nil)
    }
}
