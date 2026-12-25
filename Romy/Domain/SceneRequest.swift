import Foundation

/// A snapshot of today's itinerary when the person asks. Searching and selecting never change these plans.
struct SceneRequest: Identifiable {
    let id: UUID
    let plans: [ItineraryItemSnapshot]
    let states: Set<ActionState>
    let strength: TiredStrength?
    /// When 今 started on the day's schedule; 「旅程に入れる」 ends it at the time of the search.
    var currentStartMinutes: Int?
    /// 予定がない日も、架空の「今」の予定を作らずに検索する。
    var freeDay: Int?
    /// `id` の予定がまだ始まっていない。「今」として扱うと、その予定を飛ばして先まで休む案になるので区別する。
    var isBeforePlan = false
    /// ホームで見せた空き時間の終わり。次の予定へ向かう時間のときは、空きではないのでnil。
    var freeUntilMinutes: Int?
    var searchDate: Date = .now
    var note: String = ""

    /// The plans 今 may leave out, the stay among the plans ahead, and the fixed plan that ends the time.
    struct Ahead {
        /// Plans before the end that a way leaves out (they go to 未定); none when a chosen length ends the time.
        let between: [ItineraryItemSnapshot]
        let stay: ItineraryItemSnapshot?
        /// The first fixed plan ahead, or the plan a free time runs up to; nil when there is none and the stay's
        /// check-in or a chosen length ends it.
        let next: ItineraryItemSnapshot?
        /// When `next` starts.
        var nextStartMinutes: Int?

        /// 見送って未定へ移す予定。宿は荷物を置いて泊まる所なので、寄らない案でも旅程に残す。
        var skipped: [ItineraryItemSnapshot] { between.filter { $0.id != stay?.id } }
    }

    enum Issue: Error, Equatable {
        case missingCurrent, needsLocation

        var message: String {
            switch self {
            case .missingCurrent: "今の予定が変わりました。Homeから開き直してください。"
            case .needsLocation: "今いる場所が分かりません"
            }
        }
    }

    /// The plan that is going on; nil in a free time and on a day without plans.
    var current: ItineraryItemSnapshot? {
        isBeforePlan ? nil : plans.first { $0.id == id }
    }

    /// 空き時間のあとに始まる予定。
    var upcoming: ItineraryItemSnapshot? {
        isBeforePlan ? plans.first { $0.id == id } : nil
    }

    var day: Int? { freeDay ?? current?.day ?? upcoming?.day }

    var currentPlace: ProposalPlace? {
        current.flatMap { Self.place($0) }
    }

    /// What ends the time (2026-10-29, るわさん「どんな状態でも案がみれるようにする」): the first fixed plan ahead,
    /// even without a place (never skipped to fit a later one); otherwise the stay's check-in when it is known and
    /// still ahead; otherwise the length the person chose. A time is never guessed.
    func input(origin: ProposalPlace?, nowMinutes: Int, chosenMinutes: Int) -> Result<SceneInput, Issue> {
        guard let ahead = ahead(nowMinutes: nowMinutes) else {
            return .failure(.missingCurrent)
        }
        guard let origin else { return .failure(.needsLocation) }
        // A stay without a place or a check-in time cannot be planned around, so it is left as it is.
        let stay = ahead.stay.flatMap { hotel -> SceneInput.Stay? in
            guard let place = Self.place(hotel), let opens = hotel.notBeforeMinutes else { return nil }
            return SceneInput.Stay(title: hotel.title, place: place, checkInMinutes: opens)
        }
        let end: SceneInput.End
        let endMinutes: Int
        if let next = ahead.next, let start = ahead.nextStartMinutes {
            end = .plan(title: next.title, place: Self.place(next))
            endMinutes = start
        } else if let opens = stay?.checkInMinutes, opens > nowMinutes {
            end = .checkIn
            endMinutes = opens
        } else {
            end = .chosen
            endMinutes = nowMinutes + chosenMinutes
        }
        return .success(SceneInput(
            nowMinutes: nowMinutes, origin: origin, stay: stay, end: end, endMinutes: endMinutes, states: states,
            strength: states.contains(.tired) ? strength : nil
        ))
    }

    /// 今から使える時間。区切りの決め方は場所によらないので、現在地が分かる前でも出せる。
    func availableMinutes(nowMinutes: Int, chosenMinutes: Int) -> Int {
        let anywhere = ProposalPlace(name: "", latitude: 0, longitude: 0)
        guard case let .success(scene) = input(
            origin: anywhere, nowMinutes: nowMinutes, chosenMinutes: chosenMinutes
        ) else { return chosenMinutes }
        return max(0, scene.endMinutes - nowMinutes)
    }

    func ahead(nowMinutes: Int) -> Ahead? {
        if freeDay != nil { return Ahead(between: [], stay: nil, next: nil) }
        guard let index = plans.firstIndex(where: { $0.id == id }) else { return nil }
        let isStay: (ItineraryItemSnapshot) -> Bool = { $0.kindRaw == PlanKind.stay.rawValue }
        let first = isBeforePlan ? index : index + 1
        let remaining = Array(plans.dropFirst(first).filter { $0.doneAt == nil })
        // 空き時間は次の予定まで。時刻を決めていない予定でも、ホームで見せた空きと同じ長さにする。
        // 宿は早く着いて荷物を預けられるので、下のチェックインの扱いに任せる。
        if let freeUntilMinutes, let next = remaining.first, !isStay(next) {
            return Ahead(between: [], stay: nil, next: next, nextStartMinutes: freeUntilMinutes)
        }
        if let nextIndex = remaining.firstIndex(where: { $0.fixedStartMinutes != nil }) {
            let between = Array(remaining.prefix(nextIndex))
            return Ahead(between: between, stay: between.first(where: isStay), next: remaining[nextIndex],
                         nextStartMinutes: remaining[nextIndex].fixedStartMinutes)
        }
        if let stayIndex = remaining.firstIndex(where: { plan in
            isStay(plan) && Self.place(plan) != nil && (plan.notBeforeMinutes ?? .min) > nowMinutes
        }) {
            return Ahead(between: Array(remaining.prefix(stayIndex)), stay: remaining[stayIndex], next: nil)
        }
        // A chosen length: nothing is left out, and a stay already open can still be entered.
        let open = remaining.first { plan in
            isStay(plan) && Self.place(plan) != nil && plan.notBeforeMinutes.map { $0 <= nowMinutes } == true
        }
        return Ahead(between: [], stay: open, next: nil)
    }

    private static func place(_ item: ItineraryItemSnapshot) -> ProposalPlace? {
        guard let latitude = item.latitude, let longitude = item.longitude else { return nil }
        return ProposalPlace(name: item.title, latitude: latitude, longitude: longitude)
    }
}

extension SceneRequest {
    /// ホームで行動を選んだとき。次の予定がまだ始まっていなければ、そこまでの空き時間として探す。
    init(
        today: ActionToday, plans: [ItineraryItemSnapshot], state: ActionState, nowMinutes: Int, travelMinutes: Int
    ) {
        let start = today.now?.slot.startMinutes
        let isBeforePlan = start.map { $0 > nowMinutes } ?? false
        let isFree = if case .free = today.moment(at: nowMinutes, travelMinutes: travelMinutes) { true } else { false }
        self.init(
            id: today.now?.item.id ?? UUID(), plans: plans, states: [state], strength: nil,
            currentStartMinutes: isBeforePlan ? nil : start, freeDay: today.now == nil ? today.day : nil,
            isBeforePlan: isBeforePlan, freeUntilMinutes: isFree ? start : nil
        )
    }
}
