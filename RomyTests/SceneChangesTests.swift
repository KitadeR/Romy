import Foundation
import MapKit
@testable import Romy
import Testing

/// 旅程に入れる前に見せる「変わる所」。
@MainActor
struct SceneChangesTests {
    private typealias Item = SceneChanges.Item

    private let here = ProposalPlace(name: "現在地", latitude: 34.694, longitude: 135.195)
    /// 種類は、地図の検索が返す値のまま。
    private let cafe = ProposalPlace(
        name: "喫茶店", category: MKPointOfInterestCategory.cafe.rawValue, latitude: 34.695, longitude: 135.196
    )
    private let station = ProposalPlace(name: "駅のロッカー", latitude: 34.694, longitude: 135.194)
    private let hotel = ProposalPlace(name: "宿", latitude: 34.690, longitude: 135.190)

    private func plan(_ title: String, order: Int, start: Int? = nil, kind: PlanKind = .sight) -> ItineraryItem {
        let item = ItineraryItem(title: title, day: 1, order: order, kind: kind, latitude: 34.682, longitude: 135.198)
        item.durationMinutes = 60
        item.fixedStartMinutes = start
        return item
    }

    private func step(_ kind: SceneStep.Kind, _ place: ProposalPlace, _ start: Int, _ leave: Int) -> SceneStep {
        SceneStep(kind: kind, title: place.name, place: place, walkBeforeMinutes: 3, arriveMinutes: start,
                  startMinutes: start, leaveMinutes: leave, isUnknown: false)
    }

    private func way(_ steps: [SceneStep]) -> SceneWay {
        SceneWay(reason: .leastWalk, steps: steps, walkMinutes: 10, sitMinutes: 60, slackMinutes: 5, carryMinutes: 0)
    }

    /// 画面に出す内容と、実際に旅程へ入れる内容を同じ検索から作る。
    private func changes(
        _ steps: [SceneStep], _ plans: [ItineraryItem], isBeforePlan: Bool = false, now: Int = 820
    ) throws -> (shown: SceneChanges, applied: SceneApply) {
        let request = SceneRequest(
            id: plans[0].id, plans: plans.map { $0.snapshot() }, states: [.tired], strength: .quite,
            currentStartMinutes: isBeforePlan ? nil : 750, isBeforePlan: isBeforePlan,
            freeUntilMinutes: isBeforePlan ? plans[0].fixedStartMinutes ?? 930 : nil
        )
        let input = try request.input(origin: here, nowMinutes: now, chosenMinutes: 90).get()
        let applied = try SceneApply.make(
            way: way(steps), request: request, searchedAtMinutes: now, nowMinutes: now
        ).get()
        return (SceneChanges(way: way(steps), request: request, input: input), applied)
    }

    @Test func aFreeTimeOnlyAddsPlansAndKeepsTheNextOne() throws {
        let steps = [
            step(.lockerDrop, station, 823, 828), step(.rest, cafe, 830, 895),
            step(.lockerPickUp, station, 897, 902), step(.next, here, 925, 925)
        ]
        let (shown, applied) = try changes(steps, [plan("アトア", order: 0, start: 930)], isBeforePlan: true)
        #expect(shown.headline == "3件を足す")
        #expect(shown.items == [
            Item(kind: .adds, title: "荷物を預ける", detail: "駅のロッカー", minutes: 823),
            Item(kind: .adds, title: "カフェで休む", detail: "喫茶店", minutes: 830),
            Item(kind: .adds, title: "荷物を受け取る", detail: "駅のロッカー", minutes: 897),
            Item(kind: .keeps(isFixed: true), title: "アトア", detail: "そのまま", minutes: 930)
        ])
        #expect(applied.added.count == 3)
        #expect(applied.skipped.isEmpty)
    }

    @Test func thePlanGoingOnEndsAndTheOneInBetweenGoesToUndecided() throws {
        let plans = [plan("異人館街", order: 0), plan("博物館", order: 1), plan("アトア", order: 2, start: 930)]
        let (shown, applied) = try changes([step(.rest, cafe, 821, 902), step(.next, here, 925, 925)], plans)
        #expect(shown.headline == "1件を足して、1件は未定へ")
        #expect(shown.items == [
            Item(kind: .ends, title: "異人館街", detail: "ここで終わりにする", minutes: 820),
            Item(kind: .adds, title: "カフェで休む", detail: "喫茶店", minutes: 821),
            Item(kind: .keeps(isFixed: true), title: "アトア", detail: "そのまま", minutes: 930),
            Item(kind: .undecided, title: "博物館", detail: "未定へ移す")
        ])
        #expect(applied.added.count == 1)
        #expect(applied.skipped.map(\.title) == ["博物館"])
        #expect(applied.currentID == plans[0].id)
    }

    /// 寄らない宿も旅程に残るので、消えるように見せない。
    @Test func aStayTheWayDoesNotVisitIsShownAsKept() throws {
        let stay = plan("宿", order: 1, kind: .stay)
        stay.notBeforeMinutes = 900
        let plans = [plan("異人館街", order: 0), stay, plan("夕食", order: 2, start: 1080)]
        let (shown, applied) = try changes([step(.rest, cafe, 821, 902), step(.next, here, 925, 925)], plans)
        #expect(shown.items.map(\.title) == ["異人館街", "カフェで休む", "宿", "夕食"])
        #expect(shown.items[2] == Item(kind: .keeps(isFixed: false), title: "宿", detail: "そのまま"))
        #expect(applied.skipped.isEmpty)
    }

    @Test func checkingInAddsNothing() throws {
        let stay = plan("宿", order: 1, kind: .stay)
        stay.notBeforeMinutes = 825
        let (shown, applied) = try changes([step(.checkIn, hotel, 825, 925)], [plan("異人館街", order: 0), stay])
        #expect(shown.headline == "足す予定はありません")
        #expect(shown.items.map(\.kind) == [.ends, .keeps(isFixed: false)])
        #expect(shown.items.last?.detail == "チェックイン")
        #expect(applied.added.isEmpty)
    }

    /// 時刻を決めていない予定に鍵を付けると、予約のように見えてしまう。
    @Test func aNextPlanWithoutASetTimeIsNotShownAsFixed() throws {
        let (shown, _) = try changes([step(.rest, cafe, 821, 902)], [plan("散歩", order: 0)], isBeforePlan: true)
        #expect(shown.items.last == Item(
            kind: .keeps(isFixed: false), title: "散歩", detail: "そのまま ・ 時刻は目安", minutes: 930
        ))
    }

    @Test func aStopIsNamedByWhatToDoThere() throws {
        let next = plan("アトア", order: 0, start: 930)
        let (meal, _) = try changes([step(.eat, cafe, 821, 902)], [next], isBeforePlan: true)
        #expect(meal.items.first?.title == "食べる")
        let (park, _) = try changes([step(.rest, here, 821, 902)], [next], isBeforePlan: true)
        #expect(park.items.first?.title == "休む")
    }
}
