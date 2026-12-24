import Foundation

/// 探している間に地図へ出す店の点。調べ終えた店は黒くする。
struct SearchDot: Identifiable, Equatable {
    let place: ProposalPlace
    let isChecked: Bool

    var id: String { place.scenePlaceKey }
}
