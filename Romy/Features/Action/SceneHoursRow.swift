import SwiftUI

/// 滞在する時間帯が、公式の営業時間に入っているか。時間帯は左の時刻で分かるので、ここではくり返さない。
struct SceneHoursRow: View {
    let step: SceneStep
    let fact: SceneHours?
    let isChecking: Bool
    let isAllowed: Bool

    var body: some View {
        if isChecking {
            HStack(spacing: 8) {
                SkeletonBar(width: 16, height: 13)
                SkeletonBar(width: 160, height: 13)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("営業時間、公式の案内を確認中")
        } else if let fact, fact.status == "official" {
            if fact.permits(step) {
                SceneEvidenceRow(symbol: "checkmark", title: "営業時間内", detail: fact.windowsText,
                                 isConfirmed: true, hasBand: false)
            } else {
                SceneEvidenceRow(symbol: "exclamationmark.triangle", title: fact.caption(for: step),
                                 detail: fact.closed ? nil : fact.windowsText)
            }
        } else {
            SceneEvidenceRow(symbol: "questionmark.circle", title: "営業時間は未確認",
                             detail: isAllowed ? "公式の案内で確認できませんでした" : nil)
        }
    }
}
