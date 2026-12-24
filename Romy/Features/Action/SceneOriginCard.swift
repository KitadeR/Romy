import SwiftUI

/// 現在地が分からないときに、どこから探すかを決めてもらう。場所は推測で決めない。
struct SceneOriginCard: View {
    let hasPlanPlace: Bool
    /// 位置情報を許可していないときだけ、設定へ進めるようにする。
    let isDenied: Bool
    let onUsePlan: () -> Void
    let onChoose: () -> Void
    let onRetry: () -> Void

    var body: some View {
        SceneCard(title: "どこから探す？", detail: "現在地が分かりません") {
            VStack(spacing: 10) {
                if hasPlanPlace {
                    SceneMainButton(title: "今の予定の場所から", action: onUsePlan)
                    SceneSecondaryButton(title: "場所を選ぶ", action: onChoose)
                } else {
                    SceneMainButton(title: "場所を選ぶ", action: onChoose)
                }
                Button(isDenied ? "設定で位置情報を許可する" : "現在地をもう一度確認する", action: onRetry)
                    .font(Theme.jp(14, .medium))
                    .foregroundStyle(Theme.actionSecondary)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
            }
        }
    }
}
