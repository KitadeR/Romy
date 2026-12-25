import Foundation

// 旅程から次の固定時刻を求め、実際の徒歩経路と本人の状態から過ごし方を組み立てる。

/// What the scene is built from: now, the plans ahead in the itinerary, and the person's state.
struct SceneInput {
    struct Stay: Equatable {
        let title: String
        let place: ProposalPlace
        /// 「15:00から」; nil when check-in time is not known, which is taken as open now.
        let checkInMinutes: Int?
    }

    /// What ends the time the ways fill (SceneRequest.input).
    enum End: Equatable {
        /// A fixed plan ahead; the ways walk to it when it has a place.
        case plan(title: String, place: ProposalPlace?)
        /// The stay's check-in, with no fixed plan after it today.
        case checkIn
        /// The length the person chose, when nothing in the itinerary ends the time.
        case chosen
    }

    let nowMinutes: Int
    let origin: ProposalPlace
    /// The stay between now and the end, when there is one.
    let stay: Stay?
    let end: End
    /// When the time ends: the fixed plan's start, the check-in, or now plus the chosen length. It is not moved.
    let endMinutes: Int
    let states: Set<ActionState>
    let strength: TiredStrength?
    var preferences = ScenePreferences()

    var hasHeavyLuggage: Bool { states.contains(.heavyLuggage) }

    /// The fixed plan the ways walk to at the end, when there is one with a place.
    var next: (title: String, place: ProposalPlace)? {
        if case let .plan(title, place?) = end { return (title, place) }
        return nil
    }
}

/// One way through the time until the next plan, with every time counted in code.
struct SceneWay: Equatable {
    /// The headline that says why this way (Figma 25 3版: the reason is the title).
    enum Reason: Equatable {
        case dropFirst, dropIfAllowed, leastWalk, otherSeat, locker, lockerWithoutStay, stayNow

        var headline: String {
            switch self {
            case .dropFirst: "先に荷物を手放して、身軽に休む"
            case .dropIfAllowed: "預けられれば、身軽に休める"
            case .leastWalk: "歩くのは最小で、座ってゆっくり"
            case .otherSeat: "ほかの店で座って休む"
            case .locker: "宿に頼らず、駅で荷物を預ける"
            case .lockerWithoutStay: "ロッカーに預けて、身軽に休む"
            case .stayNow: "すぐ宿に入って休む"
            }
        }
    }

    var reason: Reason
    let steps: [SceneStep]
    let walkMinutes: Int
    /// Sitting at a rest or a meal, and in the room after check-in: an estimate, seats are not checked.
    let sitMinutes: Int
    /// Minutes between arriving at the next plan and its start; below zero when the way is late.
    let slackMinutes: Int
    /// Minutes the luggage is carried before it is let go, counted as if an unknown drop did not happen.
    /// Only used for the order, never shown (Notion 02 §6-4, 2026-10-22 ④).
    let carryMinutes: Int

    var leavesLuggageAtStay: Bool { steps.contains { $0.kind == .dropLuggage } }
    /// 荷物を預ける場所がある。ロッカーは空きが分からなくても数え、預かってもらえるか分からない宿は数えない。
    var letsLuggageGo: Bool {
        steps.contains { $0.kind == .lockerDrop || ($0.kind == .dropLuggage && !$0.isUnknown) }
    }

    /// The same way once the stay is known to keep luggage: 「先に荷物を手放して…」 and no 「？」 on the drop.
    /// The times do not change; the order is only made again the next time (Figma 23 2版 02).
    func knowingLuggageIsKept() -> SceneWay {
        let known = steps.map { step in
            guard step.kind == .dropLuggage else { return step }
            return SceneStep(
                kind: step.kind, title: step.title, place: step.place, walkBeforeMinutes: step.walkBeforeMinutes,
                arriveMinutes: step.arriveMinutes, startMinutes: step.startMinutes, leaveMinutes: step.leaveMinutes,
                isUnknown: false
            )
        }
        return SceneWay(
            reason: reason == .dropIfAllowed ? .dropFirst : reason, steps: known, walkMinutes: walkMinutes,
            sitMinutes: sitMinutes, slackMinutes: slackMinutes, carryMinutes: carryMinutes
        )
    }

    var fits: Bool { slackMinutes >= 0 }
    /// The way walks to a fixed plan at the end, so its spare minutes mean something.
    var endsAtPlan: Bool { steps.last?.kind == .next }
    var shortfallMinutes: Int { max(0, -slackMinutes) }
    var hasUnknown: Bool { steps.contains { $0.isUnknown } }
    var addedPlaces: Int {
        Set(steps.filter { [.rest, .eat, .lockerDrop].contains($0.kind) }.map(\.place.name)).count
    }
}

/// One stop of a way, with its times.
struct SceneStep: Equatable {
    enum Kind: Equatable {
        case dropLuggage, rest, eat, checkIn, lockerDrop, lockerPickUp, next

        /// How long it takes at least; a rest, a meal and the room after check-in grow to fill the time.
        var minimumMinutes: Int {
            switch self {
            case .dropLuggage, .lockerDrop, .lockerPickUp: 5
            case .rest: 20
            case .eat: 40
            case .checkIn, .next: 0
            }
        }

        var isSeated: Bool { self == .rest || self == .eat || self == .checkIn }
    }

    let kind: Kind
    let title: String
    let place: ProposalPlace
    let walkBeforeMinutes: Int
    let arriveMinutes: Int
    /// When the step begins: later than arriving only when the stay is not open yet.
    let startMinutes: Int
    let leaveMinutes: Int
    /// The step rests on a fact that is not known (「？」): keeping luggage, a free locker.
    let isUnknown: Bool
}

enum ActionScene {
    static let waysShown = 3
    /// 食事だけのときの、店で過ごす時間の目安。
    static let mealMinutes = 60
    /// Under 「荷物が重い」, how a way that keeps luggage at the stay before check-in was checked (⑤).
    typealias LuggageCheck = (ProposalPlace) async -> CheckResult
    /// 近い順の店を受け取り、希望の品が公式ページに書かれていた店の `scenePlaceKey` を返す。
    typealias WishCheck = ([ProposalPlace]) async -> Set<String>

    static let seatChip = ProposalChip(text: "座れる店", activity: .rest, query: "カフェ", category: "cafe")
    static let mealChip = ProposalChip(text: "座って食べられる店", activity: .eat, query: "レストラン", category: "restaurant")
    static let lockerChip = ProposalChip(text: "コインロッカー", query: "コインロッカー")

    static func build(
        _ input: SceneInput, search: @escaping CandidateSearch, walking: WalkingTime,
        luggageCheck: LuggageCheck = { _ in .unknown }, wishCheck: WishCheck? = nil
    ) async -> [SceneWay] {
        let radius = searchRadius(for: input)
        let seat = seatChip(for: input)
        let seatKind: SceneStep.Kind = seat.activity == .eat ? .eat : .rest
        let nearHereOnly = input.strength?.restsNearHereOnly ?? false

        let seatsHere = await ActionCandidates.gather(
            for: seat, near: input.origin, radiusMeters: radius,
            allowCategoryFallback: input.preferences.query == nil, search: search
        ).places
        var wished = await wishCheck?(seatsHere) ?? []
        var plans: [(SceneWay.Reason, [Planned])] = []
        // 選べる店を3件まで出す。荷物を預ける案があるときは、その案の場所を残す。
        func seatWays() -> Int { plans.isEmpty ? waysShown : waysShown - 1 }

        if let stay = input.stay, let checkIn = stay.checkInMinutes, checkIn > input.nowMinutes {
            let least = leastDetour(preferred(seatsHere, wished), from: input.origin, to: stay.place)
            if input.hasHeavyLuggage {
                let context = Context(
                    input: input, stay: stay, seat: seat, seatKind: seatKind, seatsHere: seatsHere, least: least,
                    radius: radius, nearHereOnly: nearHereOnly, search: search
                )
                plans += await luggageWays(
                    context, known: await luggageCheck(stay.place), wished: &wished, wishCheck: wishCheck
                )
            }
            for (index, place) in ordered(seatsHere, least: least, wished: wished, count: seatWays()).enumerated() {
                plans.append((index == 0 ? .leastWalk : .otherSeat, [
                    Planned(seatKind, place.name, place), Planned(.checkIn, stay.title, stay.place)
                ]))
            }
        } else if let stay = input.stay {
            plans += openStayWays(input, stay: stay, seats: seatsHere, wished: wished, count: seatWays())
        } else {
            let least = leastDetour(
                preferred(seatsHere, wished), from: input.origin, to: input.next?.place ?? input.origin
            )
            // 宿が旅程になくても、荷物は重い。預け先としてロッカーを探す。
            if input.hasHeavyLuggage, let steps = await lockerSteps(
                input, seatsHere: preferred(seatsHere, wished), seatKind: seatKind, radius: radius, search: search
            ) {
                plans.append((.lockerWithoutStay, steps))
            }
            for (index, place) in ordered(seatsHere, least: least, wished: wished, count: seatWays()).enumerated() {
                plans.append((index == 0 ? .leastWalk : .otherSeat, [Planned(seatKind, place.name, place)]))
            }
        }

        var ways: [SceneWay] = []
        for (reason, steps) in plans {
            let all = steps + (input.next.map { [Planned(.next, $0.title, $0.place)] } ?? [])
            guard let way = await timed(reason, all, input: input, walking: walking),
                  meetsWalkingLimits(way, strength: input.strength, walkLimit: input.preferences.walkMinutes,
                                     hasHeavyLuggage: input.hasHeavyLuggage) else { continue }
            ways.append(way)
        }
        nameLeastWalkingRest(&ways)
        return Array(order(ways, heavyLuggage: input.hasHeavyLuggage, wished: wished).prefix(waysShown))
    }

    static func searchRadius(for input: SceneInput) -> Double {
        let available = min(input.endMinutes - input.nowMinutes, input.preferences.totalMinutes ?? 24 * 60)
        let usual = WalkLimit.oneWayMinutes(availableMinutes: available, walkLess: false)
        let oneWay = input.strength?.oneWayCapMinutes.map { min($0, usual) } ?? usual
        return WalkLimit.meters(minutes: min(oneWay, input.preferences.walkMinutes ?? oneWay))
    }

    /// 川や線路を迂回すると、検索半径の内側でも一度に歩ける時間を超えることがある。
    static func seatChip(for input: SceneInput) -> ProposalChip {
        let defaultChip = input.states.contains(.hungry) ? mealChip : seatChip
        guard let query = input.preferences.query, !query.isEmpty else { return defaultChip }
        let category = input.preferences.category ?? defaultChip.category
        return ProposalChip(text: query, activity: category == "restaurant" ? .eat : .rest,
                            query: query, category: category)
    }

    /// 荷物を預けると決めたときは、預ける所と休む所の2か所までは認める。1か所だけだと、預ける案が出せない。
    static func meetsWalkingLimits(
        _ way: SceneWay, strength: TiredStrength?, walkLimit: Int? = nil, hasHeavyLuggage: Bool = false
    ) -> Bool {
        let places = max(strength?.maxAddedPlaces ?? 2, hasHeavyLuggage ? 2 : 0)
        guard way.addedPlaces <= places else { return false }
        guard let cap = [strength?.oneWayCapMinutes, walkLimit].compactMap({ $0 }).min() else { return true }
        return !way.steps.contains {
            [.rest, .eat, .dropLuggage, .lockerDrop].contains($0.kind) && $0.walkBeforeMinutes > cap
        }
    }

    private static func openStayWays(
        _ input: SceneInput, stay: SceneInput.Stay, seats: [ProposalPlace], wished: Set<String>, count: Int
    ) -> [(SceneWay.Reason, [Planned])] {
        if input.states.contains(.hungry) || input.preferences.query != nil {
            let least = leastDetour(preferred(seats, wished), from: input.origin, to: stay.place)
            return ordered(seats, least: least, wished: wished, count: count)
                .enumerated().map { index, place in
                    (index == 0 ? .leastWalk : .otherSeat, [
                        Planned(seatChip(for: input).activity == .eat ? .eat : .rest, place.name, place),
                        Planned(.checkIn, stay.title, stay.place)
                    ])
                }
        } else {
            return [(.stayNow, [Planned(.checkIn, stay.title, stay.place)])]
        }
    }

    private static func nameLeastWalkingRest(_ ways: inout [SceneWay]) {
        // Name the least-walking rest using the actual route, not its straight-line shortlist position.
        let restWays = ways.indices.filter { ways[$0].reason == .leastWalk || ways[$0].reason == .otherSeat }
        if let least = restWays.min(by: { ways[$0].walkMinutes < ways[$1].walkMinutes }) {
            for index in restWays { ways[index].reason = index == least ? .leastWalk : .otherSeat }
        }
    }

    struct Context {
        let input: SceneInput
        let stay: SceneInput.Stay
        let seat: ProposalChip
        let seatKind: SceneStep.Kind
        let seatsHere: [ProposalPlace]
        let least: ProposalPlace?
        let radius: Double
        let nearHereOnly: Bool
        let search: CandidateSearch
    }

    /// Under 「荷物が重い」: leave the luggage at the stay first (a 「？」 until the stay is known to keep it), or at
    /// a locker near here, whose free space is never known.
    private static func luggageWays(
        _ context: Context, known check: CheckResult, wished: inout Set<String>, wishCheck: WishCheck?
    ) async -> [(SceneWay.Reason, [Planned])] {
        let stay = context.stay
        let known = check == .official || check == .introduced
        var plans: [(SceneWay.Reason, [Planned])] = []
        let seatsNearStay = context.nearHereOnly ? [] : await ActionCandidates.gather(
            for: context.seat, near: stay.place, radiusMeters: context.radius,
            allowCategoryFallback: context.input.preferences.query == nil, search: context.search
        ).places
        if check != .contradicted, let wishCheck, !seatsNearStay.isEmpty {
            wished.formUnion(await wishCheck(seatsNearStay))
        }
        let nearStay = preferred(seatsNearStay, wished)
        // A stay that officially keeps no luggage is not offered (Notion 02 §6-4, 2026-10-28・29).
        if check != .contradicted,
           let byStay = nearStay.first(where: { $0.name != context.least?.name }) ?? nearStay.first {
            plans.append((known ? .dropFirst : .dropIfAllowed, [
                Planned(.dropLuggage, stay.title, stay.place, unknown: !known),
                Planned(context.seatKind, byStay.name, byStay),
                Planned(.checkIn, stay.title, stay.place)
            ]))
        }
        if let steps = await lockerSteps(
            context.input, seatsHere: preferred(context.seatsHere, wished), seatKind: context.seatKind,
            radius: context.radius, search: context.search
        ) {
            plans.append((.locker, steps + [Planned(.checkIn, stay.title, stay.place)]))
        }
        return plans
    }

    /// ロッカーに預け、その近くで休み、受け取るまで。空きは分からないので「？」を付ける。
    private static func lockerSteps(
        _ input: SceneInput, seatsHere: [ProposalPlace], seatKind: SceneStep.Kind, radius: Double,
        search: CandidateSearch
    ) async -> [Planned]? {
        let found = await ActionCandidates.gather(
            for: lockerChip, near: input.origin, radiusMeters: radius, search: search
        ).places
        guard let locker = found.first(where: { isCoinLocker($0) }),
              let seat = seatsHere.min(by: { locker.meters(to: $0) < locker.meters(to: $1) }) else { return nil }
        return [
            Planned(.lockerDrop, locker.name, locker, unknown: true),
            Planned(seatKind, seat.name, seat),
            Planned(.lockerPickUp, locker.name, locker)
        ]
    }

    /// 地図の「コインロッカー」には、荷物を預けられないものや、改札の中のものも混ざる。
    static func isCoinLocker(_ place: ProposalPlace) -> Bool {
        let name = place.name
        guard name.contains("ロッカー") else { return false }
        // 宅配の受け取り、充電器や傘の貸し出し（「コインロッカー横」など、場所の説明に名前が出る）。
        let others = ["宅配", "Amazon", "PUDO", "はこぽす", "充レン", "アイカサ", "ロッカー横", "ロッカー付近"]
        // 改札の中は、入場しないと使えない。
        let insideGate = ["ホーム", "改札内"]
        return !(others + insideGate).contains { name.contains($0) }
    }

    struct Planned {
        let kind: SceneStep.Kind
        let title: String
        let place: ProposalPlace
        let unknown: Bool

        init(_ kind: SceneStep.Kind, _ title: String, _ place: ProposalPlace, unknown: Bool = false) {
            self.kind = kind
            self.title = title
            self.place = place
            self.unknown = unknown
        }
    }

    /// The seat that adds the least straight-line distance on the way to `target`.
    private static func leastDetour(
        _ places: [ProposalPlace], from origin: ProposalPlace, to target: ProposalPlace
    ) -> ProposalPlace? {
        places.prefix(10).min {
            origin.meters(to: $0) + $0.meters(to: target) < origin.meters(to: $1) + $1.meters(to: target)
        }
    }

    /// The least-detour seat first, then the nearest others, for 「ほかの店」. 品を確認できた店を先にする。
    private static func ordered(
        _ places: [ProposalPlace], least: ProposalPlace?, wished: Set<String>, count: Int
    ) -> [ProposalPlace] {
        guard let least else { return [] }
        let others = places.filter { $0.name != least.name }
        let confirmed = others.filter { wished.contains($0.scenePlaceKey) }
        let unconfirmed = others.filter { !wished.contains($0.scenePlaceKey) }
        return [least] + (confirmed + unconfirmed).prefix(count - 1)
    }

    /// 品を確認できた店があればその中から、なければすべての店から選ぶ。
    private static func preferred(_ places: [ProposalPlace], _ wished: Set<String>) -> [ProposalPlace] {
        let confirmed = places.filter { wished.contains($0.scenePlaceKey) }
        return confirmed.isEmpty ? places : confirmed
    }

    // MARK: - ④ Counting the time

    /// The times of a way. A rest or meal before check-in grows until the stay opens; the room after check-in, or
    /// the last rest when there is no stay, grows until it is time to leave for the next plan (`marginMinutes`
    /// before it), or until the end when there is no plan to walk to. Nil when a walk has no answer.
    static func timed(
        _ reason: SceneWay.Reason, _ planned: [Planned], input: SceneInput, walking: WalkingTime
    ) async -> SceneWay? {
        var walks: [Int] = []
        var from = input.origin
        for step in planned {
            guard let minutes = await walking(from, step.place) else { return nil }
            walks.append(minutes)
            from = step.place
        }
        let hasNext = planned.last?.kind == .next
        let deadline = min(input.endMinutes - (hasNext ? ActionGap.marginMinutes : 0),
                           input.nowMinutes + (input.preferences.totalMinutes ?? 24 * 60))
        let checkInIndex = planned.firstIndex { $0.kind == .checkIn }
        var stays = planned.map { step in
            [.rest, .eat].contains(step.kind) ? input.preferences.restMinutes ?? step.kind.minimumMinutes
                : step.kind.minimumMinutes
        }

        // Before check-in (or before the next plan, or the end, when there is no stay), the last seat takes the
        // spare time.
        let split = checkInIndex ?? (hasNext ? planned.count - 1 : planned.count)
        let firstPart = (0..<split).reduce(input.nowMinutes) { time, index in time + walks[index] + stays[index] }
            + (split < planned.count ? walks[split] : 0)
        let opens = checkInIndex.flatMap { _ in input.stay?.checkInMinutes } ?? input.nowMinutes
        let target = checkInIndex == nil ? deadline : max(firstPart, opens)
        if input.preferences.restMinutes == nil,
           let seat = (0..<split).last(where: { planned[$0].kind.isSeated }) {
            let spare = max(0, target - firstPart)
            // 食事だけなら、残りの時間をすべて店で過ごすことにはしない。チェックイン待ちのときは、
            // 宿の前で待たないよう店で過ごす。
            let onlyMeal = planned[seat].kind == .eat && checkInIndex == nil
                && !input.states.contains(.tired)
            stays[seat] += onlyMeal ? min(spare, mealMinutes - stays[seat]) : spare
        }

        // After check-in, the room takes what is left before leaving for the next plan.
        if let checkInIndex {
            let start = max(firstPart, opens)
            let after = (checkInIndex + 1..<planned.count).reduce(0) { sum, index in
                sum + walks[index] + (index < planned.count - 1 ? stays[index] : 0)
            }
            stays[checkInIndex] = max(0, deadline - after - start)
        }

        var time = input.nowMinutes
        var steps: [SceneStep] = []
        for (index, step) in planned.enumerated() {
            time += walks[index]
            let arrive = time
            if step.kind == .checkIn { time = max(time, opens) }
            let start = time
            time += step.kind == .next ? 0 : stays[index]
            steps.append(SceneStep(
                kind: step.kind, title: step.title, place: step.place, walkBeforeMinutes: walks[index],
                arriveMinutes: arrive, startMinutes: start, leaveMinutes: time, isUnknown: step.unknown
            ))
        }
        // Arriving at the fixed plan counts; without one, leaving the last stop. Reaching the stay after it opens
        // is never late when its check-in is the end.
        let arrival = hasNext ? steps.last?.arriveMinutes : steps.last?.leaveMinutes
        let slack = min(input.endMinutes, input.nowMinutes + (input.preferences.totalMinutes ?? 24 * 60))
            - (arrival ?? input.nowMinutes)
        let sit = steps.filter(\.kind.isSeated).reduce(0) { $0 + $1.leaveMinutes - $1.startMinutes }
        return SceneWay(
            reason: reason, steps: steps, walkMinutes: walks.reduce(0, +), sitMinutes: sit,
            slackMinutes: input.end == .checkIn && input.preferences.totalMinutes == nil ? max(0, slack) : slack,
            carryMinutes: carryUntil(steps) - input.nowMinutes
        )
    }

    /// When the luggage is let go: at a known drop; otherwise it is counted as kept until check-in, or until the
    /// next plan when there is no stay.
    private static func carryUntil(_ steps: [SceneStep]) -> Int {
        if let drop = steps.first(where: { [.dropLuggage, .lockerDrop].contains($0.kind) && !$0.isUnknown }) {
            return drop.arriveMinutes
        }
        return (steps.first { $0.kind == .checkIn } ?? steps.last)?.startMinutes ?? 0
    }

    // MARK: - ⑥ Putting the ways in order

    /// Ways that fit first. With heavy luggage, the ones that let it go, soonest first; otherwise, the longest sit
    /// and then the least walk. 希望の品を確認できた案は、間に合う案の中で先にする。 A way resting on 「？」 is never first
    /// while a way without one is there, except a locker when the luggage is what was asked about.
    static func order(_ ways: [SceneWay], heavyLuggage: Bool, wished: Set<String> = []) -> [SceneWay] {
        func hasWish(_ way: SceneWay) -> Bool {
            way.steps.contains { [.rest, .eat].contains($0.kind) && wished.contains($0.place.scenePlaceKey) }
        }
        let sorted = ways.sorted { lhs, rhs in
            if lhs.fits != rhs.fits { return lhs.fits }
            if !lhs.fits { return lhs.shortfallMinutes < rhs.shortfallMinutes }
            if hasWish(lhs) != hasWish(rhs) { return hasWish(lhs) }
            if heavyLuggage, lhs.letsLuggageGo != rhs.letsLuggageGo { return lhs.letsLuggageGo }
            if heavyLuggage, lhs.carryMinutes != rhs.carryMinutes { return lhs.carryMinutes < rhs.carryMinutes }
            if lhs.sitMinutes != rhs.sitMinutes { return lhs.sitMinutes > rhs.sitMinutes }
            return lhs.walkMinutes < rhs.walkMinutes
        }
        guard let first = sorted.first, first.hasUnknown,
              // 空きは行くまで分からない。後ろに回すと、預けたい人にいつも預けない案を先に見せることになる。
              !(heavyLuggage && first.letsLuggageGo),
              let known = sorted.firstIndex(where: { !$0.hasUnknown && $0.fits == first.fits })
        else { return sorted }
        var result = sorted
        result.insert(result.remove(at: known), at: 0)
        return result
    }
}
