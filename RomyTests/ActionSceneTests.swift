import Foundation
import Testing
@testable import Romy

/// A stay that opens at 15:00 (「15:00から」) and the scene of the question feature (Notion 02 §6-4, 2026-10-25):
/// 14:00, tired, heavy luggage, the stay from 15:00, a booked dinner at 17:00.
@MainActor
struct ActionSceneTests {
    // MARK: 「15:00から」 in the day's times

    private func plan(_ duration: Int, fixed: Int? = nil, notBefore: Int? = nil) -> DaySchedule.Input {
        DaySchedule.Input(id: UUID(), durationMinutes: duration, fixedStartMinutes: fixed, notBeforeMinutes: notBefore)
    }

    @Test func aGuessEarlierThanCheckInWaitsUntilItOpens() {
        let schedule = DaySchedule(dayStartMinutes: 13 * 60, plans: [plan(60), plan(90, notBefore: 15 * 60), plan(60)])
        #expect(schedule.slots.map(\.startMinutes) == [13 * 60, 15 * 60, 16 * 60 + 30])
        #expect(schedule.slots[1].isFixed == false)
    }

    @Test func aLaterGuessIsNotPulledBackToCheckIn() {
        let schedule = DaySchedule(dayStartMinutes: 15 * 60, plans: [plan(60), plan(60, notBefore: 15 * 60)])
        #expect(schedule.slots[1].startMinutes == 16 * 60)
    }

    @Test func aFixedStartWinsOverCheckIn() {
        let schedule = DaySchedule(
            dayStartMinutes: 13 * 60, plans: [plan(30), plan(60, fixed: 14 * 60, notBefore: 15 * 60)]
        )
        #expect(schedule.slots[1].startMinutes == 14 * 60)
        #expect(schedule.slots[1].isFixed)
    }

    // MARK: The scene

    // 0.001 degrees of longitude here is about 91 m; walking is the straight line at 80 m a minute.
    private func place(_ name: String, east: Double, north: Double = 0) -> ProposalPlace {
        ProposalPlace(name: name, latitude: 35.0 + north, longitude: 135.0 + east)
    }

    private var origin: ProposalPlace { place("今いる所", east: 0) }
    private var hotel: ProposalPlace { place("ホテル", east: 0.006) }
    private var dinner: ProposalPlace { place("お店", east: 0.009, north: 0.002) }
    private let walking: WalkingTime = { start, end in Int((start.meters(to: end) / 80).rounded(.up)) }

    private var search: CandidateSearch {
        let cafeHere = place("駅前カフェ", east: 0.002)
        let cafeByHotel = place("宿のそばのカフェ", east: 0.0065, north: 0.0005)
        let locker = place("駅のロッカー", east: 0.001, north: -0.001)
        let diner = place("食堂", east: 0.0025)
        return { query in
            switch query.text {
            case "カフェ": [cafeHere, cafeByHotel]
            case "コインロッカー": [locker]
            case "レストラン": [diner]
            default: []
            }
        }
    }

    private func input(
        _ states: Set<ActionState>, strength: TiredStrength? = .quite, checkIn: Int? = 15 * 60, now: Int = 14 * 60
    ) -> SceneInput {
        SceneInput(
            nowMinutes: now, origin: origin,
            stay: SceneInput.Stay(title: "ホテル", place: hotel, checkInMinutes: checkIn),
            end: .plan(title: "お店", place: dinner), endMinutes: 17 * 60, states: states, strength: strength
        )
    }

    /// No fixed plan after the stay: its check-in ends the time (2026-10-29).
    private func untilCheckIn(_ states: Set<ActionState>, now: Int = 14 * 60) -> SceneInput {
        SceneInput(
            nowMinutes: now, origin: origin,
            stay: SceneInput.Stay(title: "ホテル", place: hotel, checkInMinutes: 15 * 60),
            end: .checkIn, endMinutes: 15 * 60, states: states, strength: .quite
        )
    }

    @Test func withoutAFixedPlanTheWaysEndAtTheStayAndTheDropIsStillOffered() async throws {
        let ways = await ActionScene.build(
            untilCheckIn([.tired, .heavyLuggage]), search: search, walking: walking, luggageCheck: { _ in .official }
        )
        let drop = try #require(ways.first { $0.leavesLuggageAtStay })
        #expect(drop.steps.map(\.kind) == [.dropLuggage, .rest, .checkIn])
        #expect(drop.steps.last?.startMinutes == 15 * 60)
        #expect(drop.fits)
        #expect(!drop.endsAtPlan)
    }

    @Test func aChosenLengthIsFilledByTheLastSeatWithNothingToWalkTo() async throws {
        let chosen = SceneInput(
            nowMinutes: 14 * 60, origin: origin, stay: nil, end: .chosen, endMinutes: 14 * 60 + 90,
            states: [.tired], strength: .quite
        )
        let ways = await ActionScene.build(chosen, search: search, walking: walking)
        let first = try #require(ways.first)
        #expect(first.steps.map(\.kind) == [.rest])
        #expect(first.steps.last?.leaveMinutes == 14 * 60 + 90)
        #expect(first.fits)
        #expect(!first.endsAtPlan)
    }

    /// 宿が預かってくれるか分からないだけのときは、預けない案を先にする。
    @Test func withAnUnknownDropTheWayThatDoesNotNeedItComesFirst() async {
        let withoutLocker: CandidateSearch = { [search] in $0.text == "コインロッカー" ? [] : try await search($0) }
        let ways = await ActionScene.build(input([.tired, .heavyLuggage]), search: withoutLocker, walking: walking)
        #expect(ways.first?.reason == .leastWalk)
        #expect(ways.contains { $0.reason == .dropIfAllowed })
        #expect(ways.first?.hasUnknown == false)
        let ifAllowed = ways.first { $0.reason == .dropIfAllowed }
        #expect(ifAllowed?.steps.first?.isUnknown == true)
    }

    @Test func aKnownDropComesFirstWithHeavyLuggage() async {
        let ways = await ActionScene.build(
            input([.tired, .heavyLuggage]), search: search, walking: walking, luggageCheck: { _ in .official }
        )
        #expect(ways.first?.reason == .dropFirst)
        #expect(ways.first?.steps.map(\.kind) == [.dropLuggage, .rest, .checkIn, .next])
    }

    @Test func theRestWaitsForCheckInAndTheRoomFillsTheTimeUntilDinner() async throws {
        let ways = await ActionScene.build(
            input([.tired, .heavyLuggage]), search: search, walking: walking, luggageCheck: { _ in .official }
        )
        let way = try #require(ways.first)
        let checkIn = try #require(way.steps.first { $0.kind == .checkIn })
        #expect(checkIn.startMinutes == 15 * 60)
        let last = try #require(way.steps.last)
        // The next plan is reached the margin before it starts, and the sit time is the rest plus the room.
        #expect(last.arriveMinutes == 17 * 60 - ActionGap.marginMinutes)
        #expect(way.slackMinutes == ActionGap.marginMinutes)
        let rest = try #require(way.steps.first { $0.kind == .rest })
        let seated = (rest.leaveMinutes - rest.startMinutes) + (checkIn.leaveMinutes - checkIn.startMinutes)
        #expect(way.sitMinutes == seated)
        #expect(rest.leaveMinutes + checkIn.walkBeforeMinutes <= 15 * 60 + 1)
    }

    @Test func aLockerComesBeforeAStayThatMayNotKeepLuggage() async {
        let ways = await ActionScene.build(input([.tired, .heavyLuggage]), search: search, walking: walking)
        #expect(ways.first?.reason == .locker)
        #expect(ways.first?.hasUnknown == true)
    }

    @Test func aLockerIsAlwaysUnknownAndComesAfterAStayKnownToKeepLuggage() async {
        let ways = await ActionScene.build(
            input([.tired, .heavyLuggage]), search: search, walking: walking, luggageCheck: { _ in .official }
        )
        let locker = ways.first { $0.reason == .locker }
        #expect(locker?.hasUnknown == true)
        #expect(ways.first?.reason != .locker)
    }

    @Test func aStayThatKeepsNoLuggageIsNotOffered() async {
        let ways = await ActionScene.build(
            input([.tired, .heavyLuggage]), search: search, walking: walking, luggageCheck: { _ in .contradicted }
        )
        #expect(!ways.contains { $0.leavesLuggageAtStay })
        #expect(ways.contains { $0.reason == .locker })
    }

    @Test func withoutLuggageThereIsNoDropOrLocker() async {
        let ways = await ActionScene.build(input([.tired]), search: search, walking: walking)
        #expect(!ways.isEmpty)
        #expect(ways.allSatisfy { way in !way.steps.contains { [.dropLuggage, .lockerDrop].contains($0.kind) } })
    }

    private func withoutStay(
        _ states: Set<ActionState>, strength: TiredStrength? = nil, end: SceneInput.End = .chosen
    ) -> SceneInput {
        SceneInput(nowMinutes: 14 * 60, origin: origin, stay: nil, end: end, endMinutes: 15 * 60 + 30,
                   states: states, strength: strength)
    }

    @Test func heavyLuggageLooksForALockerWithoutAStay() async throws {
        let ways = await ActionScene.build(withoutStay([.heavyLuggage]), search: search, walking: walking)
        let locker = try #require(ways.first { $0.reason == .lockerWithoutStay })
        #expect(locker.steps.map(\.kind) == [.lockerDrop, .rest, .lockerPickUp])
        #expect(locker.steps.last?.leaveMinutes == 15 * 60 + 30)
        #expect(locker.fits)
        // 空きは分からなくても、預けたい人には預けられる案を先に見せる。
        #expect(ways.first?.reason == .lockerWithoutStay)
    }

    @Test func theLockerWayReachesTheNextPlanWithTheLuggage() async throws {
        let input = withoutStay([.heavyLuggage], end: .plan(title: "お店", place: dinner))
        let ways = await ActionScene.build(input, search: search, walking: walking)
        let locker = try #require(ways.first { $0.reason == .lockerWithoutStay })
        #expect(locker.steps.map(\.kind) == [.lockerDrop, .rest, .lockerPickUp, .next])
        #expect(locker.slackMinutes >= ActionGap.marginMinutes)
    }

    @Test func noLockerWithoutHeavyLuggage() async {
        let ways = await ActionScene.build(
            withoutStay([.tired], strength: .quite), search: search, walking: walking
        )
        #expect(!ways.isEmpty)
        #expect(!ways.contains { $0.reason == .lockerWithoutStay })
    }

    /// 「4分」や「近くだけ」と「荷物も預ける」は一緒に選べる。預ける分の立ち寄りは、歩く量の制限で外さない。
    @Test(arguments: [TiredStrength.very, .cannotWalk])
    func aLockerIsOfferedEvenWhenWalkingLittle(strength: TiredStrength) async throws {
        let near = place("駅のロッカー", east: 0.0002)
        let cafe = place("近い店", east: 0.0004)
        let ways = await ActionScene.build(
            withoutStay([.tired, .heavyLuggage], strength: strength),
            search: { $0.text == "コインロッカー" ? [near] : $0.text == "カフェ" ? [cafe] : [] },
            walking: { _, _ in 2 }
        )
        let locker = try #require(ways.first { $0.reason == .lockerWithoutStay })
        #expect(locker.addedPlaces == 2)
        // 歩ける分数の上限は、荷物があっても守る。
        let far = await ActionScene.build(
            withoutStay([.tired, .heavyLuggage], strength: strength),
            search: { $0.text == "コインロッカー" ? [near] : $0.text == "カフェ" ? [cafe] : [] },
            walking: { _, _ in 5 }
        )
        #expect(!far.contains { $0.reason == .lockerWithoutStay })
    }

    @Test(arguments: [
        ("コインロッカー JR西日本-京都駅 烏丸中央東", true), ("ASTY京都 コインロッカー", true),
        ("ICOCAコインロッカー 京都駅0番ホームB", false), ("宅配ロッカー", false),
        ("充レン 元町駅 東改札外 コインロッカー横(上)", false), ("手荷物一時預かり所", false)
    ])
    func onlyLockersOutsideTheGateCount(name: String, expected: Bool) {
        #expect(ActionScene.isCoinLocker(place(name, east: 0)) == expected)
    }

    @Test func veryTiredAddsOnlyOnePlace() async {
        let ways = await ActionScene.build(
            input([.tired], strength: .very), search: search, walking: walking
        )
        #expect(!ways.isEmpty)
        #expect(ways.allSatisfy { $0.addedPlaces <= 1 })
    }

    @Test func cannotWalkRestsOnlyNearHere() async {
        let ways = await ActionScene.build(
            input([.tired, .heavyLuggage], strength: .cannotWalk), search: search, walking: walking
        )
        let rests = ways.flatMap(\.steps).filter { $0.kind == .rest }.map(\.title)
        #expect(!rests.isEmpty)
        #expect(!rests.contains("宿のそばのカフェ"))
    }

    @Test func hungryLooksForAPlaceToEat() async {
        let ways = await ActionScene.build(input([.hungry]), search: search, walking: walking)
        #expect(ways.first?.steps.first?.kind == .eat)
        #expect(ways.first?.steps.first?.title == "食堂")
    }

    /// 宿も次の予定もなく、本人が選んだ90分だけがある場面。
    private func chosenTime(_ states: Set<ActionState>) -> SceneInput {
        SceneInput(
            nowMinutes: 14 * 60, origin: origin, stay: nil, end: .chosen, endMinutes: 15 * 60 + 30,
            states: states, strength: nil
        )
    }

    @Test func onlyAMealDoesNotFillAllTheTime() async throws {
        let meal = try #require(await ActionScene.build(
            chosenTime([.hungry]), search: search, walking: walking
        ).first)
        #expect(meal.sitMinutes == ActionScene.mealMinutes)
        #expect(meal.fits)
        #expect(meal.isMealOnly)
        // 休みたいときは、食事のあとも店で休む時間に入れる。
        let rest = try #require(await ActionScene.build(
            chosenTime([.hungry, .tired]), search: search, walking: walking
        ).first)
        #expect(rest.sitMinutes > ActionScene.mealMinutes)
    }

    @Test func threeSeatsAreOfferedWhenLuggageHasNoWayOfItsOwn() async {
        let seats = [place("近い店", east: 0.001), place("中間の店", east: 0.002), place("遠い店", east: 0.003)]
        let locker = place("駅のロッカー", east: 0.001, north: -0.001)
        let withoutLocker: CandidateSearch = { $0.text == "カフェ" ? seats : [] }
        let withLocker: CandidateSearch = { $0.text == "カフェ" ? seats : $0.text == "コインロッカー" ? [locker] : [] }
        for states in [Set<ActionState>([.tired]), [.heavyLuggage]] {
            let ways = await ActionScene.build(chosenTime(states), search: withoutLocker, walking: walking)
            #expect(Set(ways.compactMap { $0.seatPlace?.name }) == ["近い店", "中間の店", "遠い店"])
        }
        let luggage = await ActionScene.build(chosenTime([.heavyLuggage]), search: withLocker, walking: walking)
        #expect(luggage.count == ActionScene.waysShown)
        #expect(luggage.contains { $0.reason == .lockerWithoutStay })
    }

    @Test func undoStaysLongerAfterAWayIsPutIn() {
        let applied = ShellNoteKind.sceneApplied(added: [], before: [])
        let added = ShellNoteKind.added(ItineraryItem(title: "店", day: 1, order: 0, kind: .food))
        #expect(applied.seconds(voiceOver: false) == 15)
        #expect(added.seconds(voiceOver: false) == 5)
        #expect(added.seconds(voiceOver: true) == 30)
    }

    @Test func aStayAlreadyOpenIsEnteredNow() async {
        let ways = await ActionScene.build(input([.tired], now: 15 * 60 + 30), search: search, walking: walking)
        #expect(ways.map(\.reason) == [.stayNow])
        #expect(ways.first?.steps.first?.startMinutes == ways.first?.steps.first?.arriveMinutes)
    }

    @Test func theWalkingCapUsesTheActualRouteNotTheStraightLineRadius() async {
        let ways = await ActionScene.build(
            input([.tired], strength: .very), search: search,
            walking: { _, _ in 12 }
        )
        #expect(ways.isEmpty)
    }

    @Test func beingHungryIsNotLostWhenTheStayIsAlreadyOpen() async {
        let ways = await ActionScene.build(input([.hungry], strength: nil, now: 930), search: search, walking: walking)
        #expect(!ways.isEmpty)
        #expect(ways.allSatisfy { $0.steps.contains { $0.kind == .eat } })
    }

    @Test func aWayThatCannotReachDinnerIsKeptBehindTheOnesThatCan() {
        func way(_ reason: SceneWay.Reason, slack: Int, unknown: Bool = false) -> SceneWay {
            let step = SceneStep(
                kind: .rest, title: "", place: origin, walkBeforeMinutes: 0, arriveMinutes: 0, startMinutes: 0,
                leaveMinutes: 0, isUnknown: unknown
            )
            return SceneWay(
                reason: reason, steps: [step], walkMinutes: 10, sitMinutes: 60, slackMinutes: slack, carryMinutes: 0
            )
        }
        let ordered = ActionScene.order([way(.otherSeat, slack: -5), way(.leastWalk, slack: 15)], heavyLuggage: false)
        #expect(ordered.map(\.reason) == [.leastWalk, .otherSeat])
        let unknownFirst = ActionScene.order(
            [way(.dropIfAllowed, slack: 15, unknown: true), way(.leastWalk, slack: 15)], heavyLuggage: true
        )
        #expect(unknownFirst.first?.reason == .leastWalk)
    }

    @Test func aLockerThatMakesThePersonLateIsNotFirst() {
        func way(_ reason: SceneWay.Reason, _ kind: SceneStep.Kind, slack: Int) -> SceneWay {
            let step = SceneStep(
                kind: kind, title: "", place: origin, walkBeforeMinutes: 0, arriveMinutes: 0, startMinutes: 0,
                leaveMinutes: 0, isUnknown: kind == .lockerDrop
            )
            return SceneWay(
                reason: reason, steps: [step], walkMinutes: 10, sitMinutes: 60, slackMinutes: slack, carryMinutes: 0
            )
        }
        let late = [way(.lockerWithoutStay, .lockerDrop, slack: -1), way(.leastWalk, .rest, slack: 8)]
        #expect(ActionScene.order(late, heavyLuggage: true).map(\.reason) == [.leastWalk, .lockerWithoutStay])
        let inTime = [way(.leastWalk, .rest, slack: 8), way(.lockerWithoutStay, .lockerDrop, slack: 8)]
        #expect(ActionScene.order(inTime, heavyLuggage: true).first?.reason == .lockerWithoutStay)
        // 荷物を預けたいと言っていないときは、空きの分からない案を先頭にしない。
        #expect(ActionScene.order(inTime, heavyLuggage: false).first?.reason == .leastWalk)
    }

    /// 比べる地図には店と預け先だけを収め、遠い行き先は向きと時間で伝える。
    @Test func theMapFramesOnlyTheStopsBeforeTheNextPlan() async throws {
        let input = withoutStay([.heavyLuggage], end: .plan(title: "お店", place: dinner))
        let ways = await ActionScene.build(input, search: search, walking: walking)
        let locker = try #require(ways.first { $0.reason == .lockerWithoutStay })
        #expect(locker.stopsToCompare.map(\.kind) == [.lockerDrop, .rest, .lockerPickUp])
        let heading = try #require(locker.heading)
        #expect(heading.title == "お店")
        #expect(heading.walkMinutes == locker.steps.last?.walkBeforeMinutes)
    }

    /// すぐ宿に入る案では、宿そのものを地図に収める。
    @Test func theStayIsFramedWhenItIsTheOnlyStop() async throws {
        let ways = await ActionScene.build(input([.tired], now: 15 * 60 + 30), search: search, walking: walking)
        let way = try #require(ways.first)
        #expect(way.stopsToCompare.map(\.kind) == [.checkIn])
        #expect(way.heading?.title == "お店")
    }

    @Test func theHeadingIsCountedClockwiseFromNorth() {
        #expect(abs(origin.degrees(to: place("北", east: 0, north: 0.001))) < 0.5)
        #expect(abs(origin.degrees(to: place("東", east: 0.001)) - 90) < 0.5)
        #expect(abs(origin.degrees(to: place("西", east: -0.001)) - 270) < 0.5)
    }
}
