import MapKit

/// 案を旅程に入れると変わる所。確認で見せる内容と、確定したあとの旅程が食い違わないように、
/// 足す予定と見送る予定は `SceneApply` と同じ決め方で選ぶ。
struct SceneChanges: Equatable {
    struct Item: Equatable {
        enum Kind: Equatable {
            case ends, adds, keeps(isFixed: Bool), undecided
        }

        let kind: Kind
        let title: String
        let detail: String
        /// 未定へ移す予定のように、時刻のないものはnil。
        var minutes: Int?
    }

    /// 旅程に並ぶ順。未定へ移す予定は旅程から外れるので最後に置く。
    let items: [Item]

    init(way: SceneWay, request: SceneRequest, input: SceneInput) {
        let ahead = request.ahead(nowMinutes: input.nowMinutes)
        var items: [Item] = []
        if let current = request.current {
            items.append(Item(kind: .ends, title: current.title, detail: "ここで終わりにする", minutes: input.nowMinutes))
        }
        for step in way.steps where step.kind != .next {
            items.append(step.isAdded
                ? Item(kind: .adds, title: step.changeTitle, detail: step.title, minutes: step.startMinutes)
                : Item(kind: .keeps(isFixed: false), title: step.title, detail: "チェックイン", minutes: step.startMinutes))
        }
        // 案で寄らない宿も旅程には残る。消えたと思われないように書く。
        if let stay = ahead?.stay, !way.steps.contains(where: { $0.kind == .checkIn }) {
            items.append(Item(kind: .keeps(isFixed: false), title: stay.title, detail: "そのまま"))
        }
        if let next = ahead?.next {
            let isFixed = next.fixedStartMinutes != nil
            items.append(Item(
                kind: .keeps(isFixed: isFixed), title: next.title,
                detail: isFixed ? "そのまま" : "そのまま ・ 時刻は目安", minutes: input.endMinutes
            ))
        }
        items += (ahead?.skipped ?? []).map { Item(kind: .undecided, title: $0.title, detail: "未定へ移す") }
        self.items = items
    }

    var headline: String {
        let added = items.count { $0.kind == .adds }, undecided = items.count { $0.kind == .undecided }
        return switch (added, undecided) {
        case (0, 0): "足す予定はありません"
        case (_, 0): "\(added)件を足す"
        case (0, _): "\(undecided)件は未定へ"
        default: "\(added)件を足して、\(undecided)件は未定へ"
        }
    }
}

private extension SceneStep {
    /// 場所の名前は下の行に書くので、することだけを書く。
    var changeTitle: String {
        switch kind {
        case .dropLuggage, .lockerDrop: "荷物を預ける"
        case .lockerPickUp: "荷物を受け取る"
        case .rest: place.category == MKPointOfInterestCategory.cafe.rawValue ? "カフェで休む" : "休む"
        case .eat: "食べる"
        case .checkIn, .next: planTitle
        }
    }
}
