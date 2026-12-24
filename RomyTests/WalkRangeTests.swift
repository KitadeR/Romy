import Foundation
import Testing
@testable import Romy

/// 「どこまで歩ける？」に出す選択肢。
struct WalkRangeTests {
    @Test(arguments: [
        (160, [3, 4, 7, 15]), (40, [3, 4, 7, 10]), (32, [3, 4, 8]), (20, [3, 5]), (16, [3, 4]), (12, [3]), (0, [0])
    ])
    func theChoicesFitTheTimeThereIs(available: Int, minutes: [Int]) {
        #expect(WalkRange.options(availableMinutes: available).map(\.minutes) == minutes)
    }

    @Test func aChoiceThatIsNotOfferedMovesToTheClosestOne() {
        let short = WalkRange.options(availableMinutes: 32)
        #expect(WalkRange.closest(to: .quite, in: short)?.minutes == 8)
        #expect(WalkRange.closest(to: .very, in: WalkRange.options(availableMinutes: 20))?.minutes == 3)
        #expect(WalkRange.closest(to: .little, in: WalkRange.options(availableMinutes: 12))?.minutes == 3)
        #expect(WalkRange.closest(to: .quite, in: WalkRange.options(availableMinutes: 160))?.strength == .quite)
    }

    @Test func theWordsSayHowFar() {
        let options = WalkRange.options(availableMinutes: 160)
        #expect(options.map(\.summary) == ["近くだけ", "片道4分まで", "片道7分まで", "片道15分まで"])
        #expect(options.map(\.searchTitle) == ["近くで探す", "片道4分で探す", "片道7分で探す", "片道15分で探す"])
    }

    /// 地図の円と、実際に店を絞る範囲がずれると、円の外の店が出てしまう。
    @Test(arguments: [160, 40, 20])
    func theCircleIsTheAreaThatIsSearched(available: Int) {
        let origin = ProposalPlace(name: "現在地", latitude: 35, longitude: 135)
        for range in WalkRange.options(availableMinutes: available) {
            let scene = SceneInput(
                nowMinutes: 840, origin: origin, stay: nil, end: .chosen, endMinutes: 840 + available,
                states: [.tired], strength: range.strength
            )
            #expect(ActionScene.searchRadius(for: scene) == range.meters)
        }
    }

    @Test func theTimeThereIsDoesNotNeedAPlace() {
        let request = SceneRequest(id: UUID(), plans: [], states: [.tired], strength: .quite, freeDay: 1)
        #expect(request.availableMinutes(nowMinutes: 840, chosenMinutes: 90) == 90)
    }
}
