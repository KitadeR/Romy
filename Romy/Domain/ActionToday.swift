import Foundation

/// What the Action Home shows about today (Figma 「参考｜ActionのHome D 観光の時間」 71:288 and 26-01, Notion 02 §6-4
/// 2026-10-27): the plan that is 今, the plans left after it, and tonight's stay.
struct ActionToday {
    struct Row {
        let item: ItineraryItem
        let slot: DaySchedule.Slot
        /// 旅程と地図の番号と同じ数。済みの予定を隠しても、番号は詰めない。
        let number: Int
    }

    /// 今日の線の先頭に何を出すか。
    enum Moment: Equatable {
        /// 次の予定まで、移動を除いても過ごせる時間がある。
        case free(untilNext: Int)
        /// 次の予定へ向かう時間。空きとして見せると、遅れる原因になる。
        case heading(untilStart: Int)
        /// 予定の途中。`left` は残りの分で、終わる時刻を過ぎると nil になる。
        case during(left: Int?)
        /// 予定は入っていたが、すべて済みにした。
        case finished
        /// 予定が1つも入っていない。
        case empty
    }

    /// これより短い空きは、店に入って休むには足りないので、空き時間として見せない。
    static let shortestFreeMinutes = 15

    let day: Int
    private let hasPlans: Bool
    /// The plan that is 今; nil when today has no plans or all are 済み.
    let now: Row?
    /// The plans after 今 that are not 済み, in order.
    let remaining: [Row]
    /// Tonight's stay, shown even when it is 今 or already 済み: the stay of tonight's night, also on a middle night of
    /// it (Notion 02 §6-5 決定 2026-10-28). Without one given, the last stay of the day.
    let stay: ItineraryItem?

    init(plans: [ItineraryItem], day: Int, schedule: DaySchedule, stay: ItineraryItem? = nil) {
        self.day = day
        hasPlans = !plans.isEmpty
        let progress = DayProgress(
            plans: plans.map { DayProgress.Input(id: $0.id, isDone: $0.doneAt != nil) }, isToday: true
        )
        let rows = plans.enumerated().compactMap { index, item in
            schedule.slot(for: item.id).map { Row(item: item, slot: $0, number: index + 1) }
        }
        now = rows.first { progress.state(of: $0.item.id) == .now }
        remaining = rows.filter { progress.state(of: $0.item.id) == .upcoming }
        self.stay = stay ?? plans.last { $0.kind == .stay }
    }

    /// `travelMinutes` は、今の予定の前の場所からそこまでの移動時間。
    func moment(at nowMinutes: Int, travelMinutes: Int = 0) -> Moment {
        guard let now else { return hasPlans ? .finished : .empty }
        let wait = now.slot.startMinutes - nowMinutes
        if wait > 0 {
            return wait - travelMinutes >= Self.shortestFreeMinutes ? .free(untilNext: wait) : .heading(untilStart: wait)
        }
        let left = now.slot.endMinutes - nowMinutes
        return .during(left: left > 0 ? left : nil)
    }

    /// 今の予定が終わってから、次の予定へ向かうまでに空く分。短いときや次が無いときは nil。
    func freeAfterNow(at nowMinutes: Int, travelMinutes: Int = 0) -> Int? {
        guard let now, let next = remaining.first else { return nil }
        let free = next.slot.startMinutes - max(now.slot.endMinutes, nowMinutes) - travelMinutes
        return free >= Self.shortestFreeMinutes ? free : nil
    }

    /// 「京都市東山区」→「東山区」: the big name is the ward, or the city when there is none (Notion 02 §6-4,
    /// 2026-10-08 「区・市の単位」).
    static func shortArea(_ area: String) -> String {
        guard area.hasSuffix("区"), let city = area.range(of: "市", options: .backwards) else { return area }
        let ward = area[city.upperBound...]
        return ward.isEmpty ? area : String(ward)
    }
}
