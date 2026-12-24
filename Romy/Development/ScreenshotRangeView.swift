#if DEBUG
import SwiftUI

/// 掲載用の「どこまで歩ける？」。検索はしない。
struct ScreenshotRangeView: View {
    @State private var strength: TiredStrength = .quite
    @State private var extras: Set<ActionState> = [.heavyLuggage]

    private let options = WalkRange.options(availableMinutes: 180)

    var body: some View {
        let selected = WalkRange.closest(to: strength, in: options) ?? options[0]
        SceneRangeScreen(
            center: ProposalPlace(
                name: "現在地", latitude: ScreenshotScene.station.latitude, longitude: ScreenshotScene.station.longitude
            ),
            widestMeters: options.map(\.meters).max() ?? 0,
            selectedMeters: selected.meters,
            others: options.filter { !$0.isNearby && $0 != selected }
        ) {
            WalkRangeCard(options: options, selected: selected, strength: $strength, extras: $extras,
                          asksFood: false, onNext: {})
        }
        .overlay(alignment: .topTrailing) { SceneCloseButton {}.padding(SceneCloseButton.insets) }
    }
}
#endif
