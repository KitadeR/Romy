import Foundation

/// 「どこまで歩ける？」の1つの選択肢。分数は片道で、地図の円は検索で店を絞る範囲と同じ大きさになる。
struct WalkRange: Identifiable, Equatable {
    let strength: TiredStrength
    let minutes: Int

    var id: TiredStrength { strength }
    var isNearby: Bool { strength == .cannotWalk }
    var meters: Double { WalkLimit.meters(minutes: minutes) }

    var summary: String { isNearby ? "近くだけ" : "片道\(minutes)分まで" }
    var searchTitle: String { isNearby ? "近くで探す" : "片道\(minutes)分で探す" }

    /// 近い順の選択肢。いちばん広い範囲は、次の予定までの時間で変わる。
    /// 時間が足りずに歩けない分数と、いちばん広い範囲と1分しか違わない分数は出さない。
    static func options(availableMinutes: Int) -> [WalkRange] {
        let usual = WalkLimit.oneWayMinutes(availableMinutes: availableMinutes, walkLess: false)
        let near = min(TiredStrength.cannotWalk.oneWayCapMinutes ?? usual, usual)
        var options = [WalkRange(strength: .cannotWalk, minutes: near)]
        for strength in [TiredStrength.very, .quite] {
            if let cap = strength.oneWayCapMinutes, usual - cap >= 2 {
                options.append(WalkRange(strength: strength, minutes: cap))
            }
        }
        if usual > near { options.append(WalkRange(strength: .little, minutes: usual)) }
        return options
    }

    /// 選んだ段が時間の都合で出ていないときは、分数がいちばん近い選択肢にする。
    static func closest(to strength: TiredStrength, in options: [WalkRange]) -> WalkRange? {
        if let same = options.first(where: { $0.strength == strength }) { return same }
        guard let cap = strength.oneWayCapMinutes else { return options.last }
        return options.min { abs($0.minutes - cap) < abs($1.minutes - cap) }
    }
}
