import Foundation
import Testing
@testable import Romy

/// What the Action Home shows about today (Figma 71:288, 26-01).
@MainActor
struct ActionTodayTests {
    private func schedule(_ plans: [ItineraryItem]) -> DaySchedule {
        DaySchedule(dayStartMinutes: 13 * 60, plans: plans.map {
            DaySchedule.Input(
                id: $0.id, durationMinutes: 60, fixedStartMinutes: $0.fixedStartMinutes,
                notBeforeMinutes: $0.notBeforeMinutes
            )
        })
    }

    private var scene: [ItineraryItem] {
        let temple = ItineraryItem(title: "東本願寺", day: 2, order: 0, kind: .sight)
        let hotel = ItineraryItem(title: "ホテル", day: 2, order: 1, kind: .stay)
        hotel.notBeforeMinutes = 15 * 60
        let dinner = ItineraryItem(title: "お店", day: 2, order: 2, kind: .food)
        dinner.fixedStartMinutes = 17 * 60
        return [temple, hotel, dinner]
    }

    @Test func theFirstPlanNotDoneIsNowAndTheRestFollow() {
        let plans = scene
        let today = ActionToday(plans: plans, day: 2, schedule: schedule(plans))
        #expect(today.now?.item.title == "東本願寺")
        #expect(today.now?.slot.startMinutes == 13 * 60)
        #expect(today.remaining.map(\.item.title) == ["ホテル", "お店"])
        #expect(today.remaining.map(\.slot.startMinutes) == [15 * 60, 17 * 60])
        #expect(today.stay?.title == "ホテル")
    }

    @Test func aPlanMarkedDoneMovesNowOnAndLeavesTheRest() {
        let plans = scene
        plans[0].doneAt = .now
        let today = ActionToday(plans: plans, day: 2, schedule: schedule(plans))
        #expect(today.now?.item.title == "ホテル")
        #expect(today.remaining.map(\.item.title) == ["お店"])
        #expect(today.stay?.title == "ホテル")
    }

    @Test func aDayWithEverythingDoneHasNoNow() {
        let plans = scene
        for plan in plans { plan.doneAt = .now }
        let today = ActionToday(plans: plans, day: 2, schedule: schedule(plans))
        #expect(today.now == nil)
        #expect(today.remaining.isEmpty)
    }

    @Test func theBigNameIsTheWard() {
        #expect(ActionToday.shortArea("京都市東山区") == "東山区")
        #expect(ActionToday.shortArea("港区") == "港区")
        #expect(ActionToday.shortArea("神戸市") == "神戸市")
        #expect(ActionToday.shortArea("音更町") == "音更町")
    }

    @Test func theNumbersStayAsInTheItinerary() {
        let plans = scene
        plans[0].doneAt = .now
        let today = ActionToday(plans: plans, day: 2, schedule: schedule(plans))
        #expect(today.now?.number == 2)
        #expect(today.remaining.map(\.number) == [3])
    }

    /// 今の予定はホテルで、15:00から16:00まで。次のお店は17:00に固定。
    private var atTheHotel: ActionToday {
        let plans = scene
        plans[0].doneAt = .now
        return ActionToday(plans: plans, day: 2, schedule: schedule(plans))
    }

    @Test func aLongWaitIsFreeTime() {
        #expect(atTheHotel.moment(at: 14 * 60) == .free(untilNext: 60))
        #expect(atTheHotel.moment(at: 14 * 60 + 45) == .free(untilNext: 15))
        #expect(atTheHotel.moment(at: 14 * 60 + 46) == .heading(untilStart: 14))
    }

    @Test func aWaitTakenUpByTheMoveIsNotFreeTime() {
        #expect(atTheHotel.moment(at: 14 * 60 + 30, travelMinutes: 15) == .free(untilNext: 30))
        #expect(atTheHotel.moment(at: 14 * 60 + 30, travelMinutes: 16) == .heading(untilStart: 30))
    }

    @Test func aPlanCountsDownAndThenOnlyWaitsForItsMark() {
        #expect(atTheHotel.moment(at: 15 * 60) == .during(left: 60))
        #expect(atTheHotel.moment(at: 15 * 60 + 59) == .during(left: 1))
        #expect(atTheHotel.moment(at: 16 * 60) == .during(left: nil))
    }

    @Test func aDayWithoutPlansIsNotADayThatIsOver() {
        let none = ActionToday(plans: [], day: 2, schedule: schedule([]))
        #expect(none.moment(at: 12 * 60) == .empty)
        let plans = scene
        for plan in plans { plan.doneAt = .now }
        let over = ActionToday(plans: plans, day: 2, schedule: schedule(plans))
        #expect(over.moment(at: 20 * 60) == .finished)
    }

    @Test func theFreeTimeAfterNowLeavesOutTheMoveAndShrinksWhenRunningLate() {
        #expect(atTheHotel.freeAfterNow(at: 15 * 60 + 20) == 60)
        #expect(atTheHotel.freeAfterNow(at: 15 * 60 + 20, travelMinutes: 20) == 40)
        #expect(atTheHotel.freeAfterNow(at: 16 * 60 + 30) == 30)
        #expect(atTheHotel.freeAfterNow(at: 16 * 60 + 50) == nil)
    }
}
