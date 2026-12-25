import CoreLocation
import Foundation

/// 店や預け先を出たあとに向かう、宿か次の予定。
struct SceneHeading: Equatable {
    let title: String
    let walkMinutes: Int
    /// 北を0とした、時計回りの向き。
    let degrees: Double
}

extension SceneWay {
    /// 立ち寄る所を終えて、宿か次の予定へ向かい始める位置。すぐ宿に入る案では、宿そのものが立ち寄る所になる。
    private var headingIndex: Int? {
        steps.indices.first { $0 > 0 && [.checkIn, .next].contains(steps[$0].kind) }
    }

    /// 比べるときに地図へ収める所。遠い行き先まで入れると、近くに集まる店のピンが重なって選べなくなる。
    var stopsToCompare: [SceneStep] { Array(steps.prefix(headingIndex ?? steps.count)) }

    var heading: SceneHeading? {
        guard let index = headingIndex else { return nil }
        let step = steps[index]
        guard step.walkBeforeMinutes > 0 else { return nil }
        return SceneHeading(title: step.title, walkMinutes: step.walkBeforeMinutes,
                            degrees: steps[index - 1].place.degrees(to: step.place))
    }
}

extension ProposalPlace {
    /// 北を0とした、時計回りの向き。
    func degrees(to other: ProposalPlace) -> Double {
        let start = latitude * .pi / 180, end = other.latitude * .pi / 180
        let east = (other.longitude - longitude) * .pi / 180
        let angle = atan2(sin(east) * cos(end), cos(start) * sin(end) - sin(start) * cos(end) * cos(east))
        return (angle * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }
}
