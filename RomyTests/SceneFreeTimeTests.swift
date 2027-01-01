import Foundation
@testable import Romy
import SwiftData
import Testing

/// 次の予定がまだ始まっていない空き時間に、ホームから「休む」などを押したとき。
@MainActor
struct SceneFreeTimeTests {
    private let here = ProposalPlace(name: "現在地", latitude: 34.694, longitude: 135.195)
    private let cafe = ProposalPlace(name: "カフェ", category: "cafe", latitude: 34.695, longitude: 135.196)

    private func plan(_ title: String, order: Int, start: Int? = nil, kind: PlanKind = .sight) -> ItineraryItem {
        let item = ItineraryItem(title: title, day: 1, order: order, kind: kind, latitude: 34.682, longitude: 135.198)
        item.durationMinutes = 60
        item.fixedStartMinutes = start
        return item
    }

    private func request(
        _ plans: [ItineraryItem], dayStart: Int = 9 * 60, now: Int, travel: Int = 0
    ) -> SceneRequest {
        let schedule = DaySchedule(dayStartMinutes: dayStart, plans: plans.map {
            DaySchedule.Input(
                id: $0.id, durationMinutes: $0.durationMinutes, fixedStartMinutes: $0.fixedStartMinutes,
                notBeforeMinutes: $0.notBeforeMinutes
            )
        })
        return SceneRequest(
            today: ActionToday(plans: plans, day: 1, schedule: schedule), plans: plans.map { $0.snapshot() },
            state: .tired, nowMinutes: now, travelMinutes: travel
        )
    }

    @Test func theTimeEndsAtTheNextPlanEvenWithAnotherFixedPlanAfterIt() throws {
        let plans = [plan("水族館", order: 0, start: 930), plan("夕食", order: 1, start: 1080)]
        let request = request(plans, now: 820)
        let input = try request.input(origin: here, nowMinutes: 820, chosenMinutes: 90).get()
        #expect(input.endMinutes == 930)
        #expect(input.next?.title == "水族館")
        #expect(request.current == nil)
        #expect(request.upcoming?.title == "水族館")
        #expect(request.ahead(nowMinutes: 820)?.between.isEmpty == true)
    }

    @Test func aFreeTimeBeforeAPlanWithoutASetTimeEndsWhereHomeSaysItDoes() throws {
        let plans = [plan("散歩", order: 0), plan("夕食", order: 1, start: 1080)]
        let request = request(plans, dayStart: 900, now: 820)
        let input = try request.input(origin: here, nowMinutes: 820, chosenMinutes: 90).get()
        #expect(input.endMinutes == 900)
        #expect(input.next?.title == "散歩")
    }

    @Test func headingToAPlanWithoutASetTimeStillLeavesRoomToRest() throws {
        let plans = [plan("散歩", order: 0), plan("夕食", order: 1, start: 1080)]
        let request = request(plans, dayStart: 830, now: 820)
        let input = try request.input(origin: here, nowMinutes: 820, chosenMinutes: 90).get()
        #expect(input.endMinutes == 1080)
        #expect(request.current == nil)
        #expect(request.ahead(nowMinutes: 820)?.between.map(\.title) == ["散歩"])
    }

    @Test func aPlanThatHasStartedIsStillNow() throws {
        let plans = [plan("水族館", order: 0, start: 800), plan("夕食", order: 1, start: 1080)]
        let request = request(plans, now: 820)
        #expect(request.current?.title == "水族館")
        #expect(try request.input(origin: here, nowMinutes: 820, chosenMinutes: 90).get().endMinutes == 1080)
    }

    @Test func theStayAheadKeepsItsCheckIn() throws {
        let hotel = plan("宿", order: 0, kind: .stay)
        hotel.notBeforeMinutes = 900
        let request = request([hotel], dayStart: 780, now: 820)
        let input = try request.input(origin: here, nowMinutes: 820, chosenMinutes: 90).get()
        #expect(input.end == .checkIn)
        #expect(input.stay?.title == "宿")
    }

    @Test func theWayGoesBeforeTheNextPlanAndLeavesItsLengthAlone() throws {
        let container = try ModelContainer(
            for: Trip.self, ItineraryItem.self, WishPlace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let trip = Trip(name: "神戸旅行", isNameAuto: true, destinations: [], dates: .days(1))
        context.insert(trip)
        let museum = plan("美術館", order: 0, start: 600)
        museum.doneAt = .now
        let aquarium = plan("水族館", order: 1, start: 930)
        for item in [museum, aquarium] {
            context.insert(item)
            item.trip = trip
        }
        let change = try SceneApply.make(
            way: restWay, request: request(trip.items(on: 1), now: 820), searchedAtMinutes: 820, nowMinutes: 821
        ).get()
        let (added, _) = trip.apply(change)
        for item in added {
            context.insert(item)
            item.trip = trip
        }
        #expect(trip.items(on: 1).map(\.title) == ["美術館", "カフェで休む", "水族館"])
        // 前の予定の終わりから数えず、案と同じ時刻に置く。
        #expect(added.first?.fixedStartMinutes == 821)
        #expect(aquarium.durationMinutes == 60)
        #expect(aquarium.fixedStartMinutes == 930)
    }

    @Test func theItineraryShowsTheSameTimesAsTheWay() throws {
        let container = try ModelContainer(
            for: Trip.self, ItineraryItem.self, WishPlace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let trip = Trip(name: "神戸旅行", isNameAuto: true, destinations: [], dates: .days(1))
        context.insert(trip)
        let aquarium = plan("水族館", order: 0, start: 980)
        context.insert(aquarium)
        aquarium.trip = trip
        // ロッカーとカフェの間は、地図の答えが1分25秒の道。
        let walk = TravelEstimate(seconds: 85, meters: 101).minutes
        func step(_ kind: SceneStep.Kind, _ place: ProposalPlace, _ start: Int, _ leave: Int) -> SceneStep {
            SceneStep(
                kind: kind, title: place.name, place: place, walkBeforeMinutes: walk, arriveMinutes: start,
                startMinutes: start, leaveMinutes: leave, isUnknown: false
            )
        }
        let way = SceneWay(
            reason: .lockerWithoutStay,
            steps: [
                step(.lockerDrop, here, 876, 881), step(.rest, cafe, 883, 937),
                step(.lockerPickUp, here, 939, 944), step(.next, here, 965, 965)
            ],
            walkMinutes: 30, sitMinutes: 54, slackMinutes: 15, carryMinutes: 26
        )
        let change = try SceneApply.make(
            way: way, request: request(trip.items(on: 1), now: 871), searchedAtMinutes: 871, nowMinutes: 872
        ).get()
        for item in trip.apply(change).added {
            context.insert(item)
            item.trip = trip
        }
        let schedule = trip.schedule(of: trip.items(on: 1)) { _, _ in walk }
        #expect(schedule.slots.map(\.startMinutes) == [876, 883, 939, 980])
    }

    @Test func aPlanLeftOutOnTheWayDoesNotPushTheRestToTheEndOfTheDay() throws {
        let container = try ModelContainer(
            for: Trip.self, ItineraryItem.self, WishPlace.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = ModelContext(container)
        let trip = Trip(name: "神戸旅行", isNameAuto: true, destinations: [], dates: .days(1))
        context.insert(trip)
        for item in [plan("散歩", order: 0), plan("夕食", order: 1, start: 1080)] {
            context.insert(item)
            item.trip = trip
        }
        let change = try SceneApply.make(
            way: restWay, request: request(trip.items(on: 1), dayStart: 830, now: 820),
            searchedAtMinutes: 820, nowMinutes: 821
        ).get()
        let (added, _) = trip.apply(change)
        for item in added {
            context.insert(item)
            item.trip = trip
        }
        #expect(trip.items(on: 1).map(\.title) == ["カフェで休む", "夕食"])
        #expect(trip.items(on: nil).map(\.title) == ["散歩"])
    }

    private var restWay: SceneWay {
        SceneWay(
            reason: .leastWalk,
            steps: [SceneStep(kind: .rest, title: "カフェ", place: cafe, walkBeforeMinutes: 1, arriveMinutes: 821,
                              startMinutes: 821, leaveMinutes: 902, isUnknown: false)],
            walkMinutes: 1, sitMinutes: 81, slackMinutes: 8, carryMinutes: 0
        )
    }
}
