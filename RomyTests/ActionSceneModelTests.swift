import Foundation
import MapKit
import Testing
@testable import Romy

@MainActor
struct ActionSceneModelTests {
    private var origin: ProposalPlace { ProposalPlace(name: "今", latitude: 35, longitude: 135) }

    private func request(states: Set<ActionState> = [.tired]) -> SceneRequest {
        let current = ItineraryItem(title: "今", day: 1, order: 0, kind: .sight, latitude: 35, longitude: 135)
        let next = ItineraryItem(title: "予約", day: 1, order: 1, kind: .food, latitude: 35.002, longitude: 135)
        next.fixedStartMinutes = 1020
        return SceneRequest(id: current.id, plans: [current.snapshot(), next.snapshot()], states: states, strength: nil)
    }

    @Test func searchFailureIsDifferentFromFindingNoCandidates() async {
        let empty = ActionSceneModel(request: request(), search: { _ in [] })
        await empty.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        #expect(empty.phase == .ready)
        #expect(empty.ways.isEmpty)
        #expect(!empty.searchFailed)
        let failed = ActionSceneModel(request: request(), search: { _ in throw URLError(.notConnectedToInternet) })
        await failed.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(failed.phase == .ready)
        #expect(failed.ways.isEmpty)
        #expect(failed.searchFailed)
    }

    @Test func aMissingRouteDoesNotBecomeZeroMinutesOrAnEmptySearch() async {
        let routes = SceneRoutes { _, _ in throw URLError(.notConnectedToInternet) }
        let place = ProposalPlace(name: "カフェ", latitude: 35.001, longitude: 135)
        let model = ActionSceneModel(request: request(), routes: routes, search: { _ in [place] })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        #expect(model.ways.isEmpty)
        #expect(model.routeFailed)
        #expect(!model.searchFailed)
    }

    @Test func noStatesDoesNotSearchAndChangingStatesRetainsTheStrength() async {
        var queries = 0
        let model = ActionSceneModel(request: request(states: []), search: { _ in queries += 1; return [] })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: false)
        #expect(model.phase == .empty)
        #expect(queries == 0)
        model.edit(states: [.tired, .heavyLuggage], strength: .cannotWalk)
        #expect(model.states == [.tired, .heavyLuggage])
        #expect(model.strength == .cannotWalk)
    }

    @Test func selectionDoesNotChangeTheItineraryAndRefreshClearsSelection() async throws {
        let routes = SceneRoutes { _, _ in SceneRoute(minutes: 3, polyline: MKPolyline()) }
        let place = ProposalPlace(name: "カフェ", latitude: 35.001, longitude: 135)
        let model = ActionSceneModel(request: request(), routes: routes, search: { _ in [place] })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        model.selectedID = try #require(model.ways.first?.id)
        #expect(model.selected != nil)
        #expect(model.request.plans.count == 2)
        #expect(model.request.plans.last?.fixedStartMinutes == 1020)
        await model.refresh(origin: origin, nowMinutes: 850, usesPlanPlace: true)
        #expect(model.selected == nil)
    }

    @Test func replacingOneStopRetimesBothLegsAndKeepsOtherOptions() async throws {
        let cafe = ProposalPlace(name: "駅前カフェ", latitude: 35.0003, longitude: 135)
        let bakery = ProposalPlace(name: "広場のカフェ", latitude: 35.0008, longitude: 135)
        let routes = SceneRoutes { from, destination in
            let minutes = from == bakery || destination == bakery ? 7 : 3
            return SceneRoute(minutes: minutes, polyline: MKPolyline())
        }
        let model = ActionSceneModel(request: request(), routes: routes, search: { _ in [cafe, bakery, bakery] })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        let first = try #require(model.ways.first)
        let other = try #require(model.ways.last)
        let result = await model.replacements(for: first, at: 0)
        let choice = try #require(result.choices.first)
        #expect(result.choices.count == 1)
        #expect(choice.way.walkMinutes - first.way.walkMinutes == 8)
        #expect(choice.way.sitMinutes - first.way.sitMinutes == -8)
        #expect(model.ways.first?.way == first.way)

        #expect(model.replace(choice))
        #expect(!model.replace(choice))
        #expect(model.ways.first?.way.steps.first?.place == bakery)
        #expect(model.ways.first?.way.steps.last?.place == first.way.steps.last?.place)
        #expect(model.ways.last?.way == other.way)
        #expect(model.request.plans.count == 2)
        #expect(model.request.plans.last?.fixedStartMinutes == 1020)

        await model.refresh(origin: origin, nowMinutes: 841, usesPlanPlace: true)
        #expect(!model.replace(choice))
    }

    @Test func missingAndLateReplacementRoutesLeaveTheOriginalIntact() async throws {
        let original = ProposalPlace(name: "駅前", latitude: 35.0004, longitude: 135)
        let late = ProposalPlace(name: "川向こう", latitude: 35.0007, longitude: 135)
        let missing = ProposalPlace(name: "路地裏", latitude: 35.0008, longitude: 135)
        let routes = SceneRoutes { from, destination in
            if destination == missing { throw URLError(.notConnectedToInternet) }
            return SceneRoute(minutes: from == late || destination == late ? 95 : 2, polyline: MKPolyline())
        }
        let model = ActionSceneModel(request: request(), routes: routes, search: { _ in [original, late, missing] })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        let option = try #require(model.ways.first)
        let result = await model.replacements(for: option, at: 0)
        let choice = try #require(result.choices.first)
        #expect(result.incomplete)
        #expect(choice.place == late)
        #expect(choice.way.shortfallMinutes > 0)
        #expect(!model.replace(choice))
        #expect(model.ways.first?.way == option.way)
    }

    /// 短い範囲でも、荷物を預ける案の店を入れ替えられる。
    @Test func aShortWalkWithLuggageCanStillReplaceTheSeat() async throws {
        let locker = ProposalPlace(name: "コインロッカー", latitude: 35.0002, longitude: 135)
        let cafes = [ProposalPlace(name: "駅前カフェ", latitude: 35.0003, longitude: 135),
                     ProposalPlace(name: "広場のカフェ", latitude: 35.0008, longitude: 135)]
        let base = request()
        let scene = SceneRequest(
            id: base.id, plans: base.plans, states: [.tired, .heavyLuggage], strength: .very
        )
        let model = ActionSceneModel(
            request: scene, routes: SceneRoutes { _, _ in SceneRoute(minutes: 2, polyline: MKPolyline()) },
            search: { $0.text == ActionScene.lockerChip.query ? [locker] : cafes }
        )
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        let option = try #require(model.ways.first { $0.way.addedPlaces == 2 })
        let seat = try #require(option.way.steps.firstIndex { $0.kind == .rest })
        #expect(!(await model.replacements(for: option, at: seat)).choices.isEmpty)
    }

    private func luggageModel(
        strength: TiredStrength? = nil, lockers: [ProposalPlace], walk: Int = 2
    ) async -> ActionSceneModel {
        let cafe = ProposalPlace(name: "カフェ", latitude: 35.0003, longitude: 135)
        let routes = SceneRoutes { _, destination in
            SceneRoute(minutes: destination.name.contains("ロッカー") ? walk : 2, polyline: MKPolyline())
        }
        let states: Set<ActionState> = strength == nil ? [.heavyLuggage] : [.heavyLuggage, .tired]
        var scene = request(states: states)
        scene = SceneRequest(id: scene.id, plans: scene.plans, states: states, strength: strength)
        let model = ActionSceneModel(request: scene, routes: routes, search: { query in
            query.text == ActionScene.lockerChip.query ? lockers : [cafe]
        })
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        return model
    }

    @Test func saysWhyThereIsNoWayToLeaveTheLuggage() async {
        let locker = ProposalPlace(name: "駅のコインロッカー", latitude: 35.0005, longitude: 135)
        let found = await luggageModel(lockers: [locker])
        #expect(found.ways.contains { $0.way.reason == .lockerWithoutStay })
        #expect(found.luggageMessage == nil)
        let none = await luggageModel(lockers: [])
        #expect(!none.ways.isEmpty)
        #expect(none.luggageMessage == "地図では、近くにコインロッカーが見つかりませんでした")
        let far = await luggageModel(strength: .quite, lockers: [locker], walk: 9)
        #expect(far.luggageMessage == "ロッカーは、歩ける範囲にありませんでした")
        let tired = await luggageModel(strength: .very, lockers: [locker])
        #expect(tired.ways.contains { $0.way.reason == .lockerWithoutStay })
        #expect(tired.luggageMessage == nil)
    }

    /// 探している間の点。範囲の外や、ほかの点と重なる店は出さず、徒歩の道を調べた店は黒くする。
    @Test func dotsShowWhatWasFoundInsideTheCircle() async {
        let places = [("近い店", 0.001), ("隣の店", 0.00105), ("中ほどの店", 0.004), ("遠い店", 0.05)].map {
            ProposalPlace(name: $0.0, latitude: 35 + $0.1, longitude: 135)
        }
        let model = ActionSceneModel(
            request: request(), routes: SceneRoutes { _, _ in SceneRoute(minutes: 2, polyline: MKPolyline()) },
            search: { _ in places }
        )
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        let names = model.searchDots.map(\.place.name)
        #expect(names.first == "近い店")
        #expect(names.contains("中ほどの店"))
        #expect(!names.contains("遠い店"))
        #expect(model.searchDots.contains { $0.isChecked })
        // 案に出る店は、近くに別の点があっても必ず出す。
        for option in model.ways {
            #expect(option.way.seatPlace.map { names.contains($0.name) } == true)
        }
        model.edit(states: [.hungry], strength: nil)
        #expect(model.phase == .searching && model.ways.isEmpty)
    }

    @Test func aFailedSearchIsNotReportedAsNoLocker() async {
        let cafe = ProposalPlace(name: "カフェ", latitude: 35.0003, longitude: 135)
        let model = ActionSceneModel(
            request: request(states: [.heavyLuggage]),
            routes: SceneRoutes { _, _ in SceneRoute(minutes: 2, polyline: MKPolyline()) },
            search: { query in
                if query.text == ActionScene.lockerChip.query { throw URLError(.notConnectedToInternet) }
                return [cafe]
            }
        )
        await model.refresh(origin: origin, nowMinutes: 840, usesPlanPlace: true)
        #expect(!model.ways.isEmpty)
        #expect(model.searchFailed)
        #expect(model.luggageMessage == nil)
    }
}
