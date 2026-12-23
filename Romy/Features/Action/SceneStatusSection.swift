import SwiftUI

/// 詳細の「確認の状況」。品・営業時間・荷物・席を1か所に集め、確かめたことと未確認を並べる。
struct SceneStatusSection: View {
    let model: ActionSceneModel
    let option: SceneOption
    let hoursAllowed: Bool
    let onAllowHours: () -> Void

    private var seats: [SceneStep] {
        option.way.steps.filter { $0.kind == .rest || $0.kind == .eat }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("確認の状況").font(Theme.jp(15, .bold)).accessibilityAddTraits(.isHeader)
            if let wish = model.wish(for: option) { SceneEvidenceRow(wish: wish, explains: true) }
            luggage
            ForEach(seats, id: \.place.scenePlaceKey) { step in
                SceneHoursRow(
                    step: step, fact: model.freshHours(at: step.place),
                    isChecking: model.checkingHours.contains(step.place.scenePlaceKey), isAllowed: hoursAllowed
                )
            }
            if !seats.isEmpty { SceneEvidenceRow(symbol: "questionmark.circle", title: "席の空きは未確認") }
            if !hoursAllowed, !seats.isEmpty {
                Button("営業時間を調べる", action: onAllowHours)
                    .buttonStyle(.glass).font(Theme.jp(13, .medium)).frame(minHeight: 44)
            }
            Text("公式ページを自動で読んだ結果です（営業時間はAIが確認）。変わることがあります。徒歩と\(option.way.seatKind == .eat ? "滞在" : "休憩")の時間は目安です。")
                .font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var luggage: some View {
        if case .checked(let fact) = option.luggage {
            LuggageFactDetail(fact: fact)
        } else if let caption = option.luggageCaption {
            SceneEvidenceRow(symbol: "ellipsis.circle", title: caption)
        } else if let caption = option.way.luggageUnknownCaption {
            SceneEvidenceRow(symbol: "questionmark.circle", title: caption)
        }
    }
}

/// 滞在する時間帯が、公式の営業時間に入っているか。
private struct SceneHoursRow: View {
    let step: SceneStep
    let fact: SceneHours?
    let isChecking: Bool
    let isAllowed: Bool

    var body: some View {
        if isChecking {
            HStack(spacing: 8) {
                SkeletonBar(width: 16, height: 13)
                SkeletonBar(width: 200, height: 13)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("営業時間、公式の案内を確認中")
        } else if let fact, fact.status == "official" {
            if fact.permits(step) {
                SceneEvidenceRow(symbol: "checkmark", title: "\(stay)は営業時間内",
                                 detail: "公式ページで確認 · \(fact.windowsText)", isConfirmed: true)
            } else {
                SceneEvidenceRow(symbol: "exclamationmark.triangle", title: fact.caption(for: step),
                                 detail: fact.closed ? nil : "公式ページで確認 · \(fact.windowsText)")
            }
        } else {
            SceneEvidenceRow(symbol: "questionmark.circle", title: "営業時間は未確認",
                             detail: isAllowed ? "公式の案内で確認できませんでした" : nil)
        }
    }

    private var stay: String {
        "\(DaySchedule.clock(step.startMinutes))〜\(DaySchedule.clock(step.leaveMinutes))"
    }
}
