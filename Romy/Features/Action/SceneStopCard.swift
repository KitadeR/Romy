import SwiftUI

/// 荷物を預ける・受け取る・宿に入る所のカード。
struct SceneStopCard: View {
    let step: SceneStep
    let option: SceneOption
    let checkInMinutes: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(Theme.jp(16, .bold))
            if let detail {
                Text(detail).font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
            }
            luggage
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .modifier(DayLineCard())
        .accessibilityElement(children: .contain)
    }

    private var title: String {
        switch step.kind {
        case .dropLuggage, .lockerDrop: "荷物を預ける"
        case .lockerPickUp: "荷物を受け取る"
        case .checkIn, .rest, .eat, .next: step.planTitle
        }
    }

    private var detail: String? {
        switch step.kind {
        case .dropLuggage, .lockerDrop: step.title
        case .checkIn:
            [checkInMinutes.map { "\(DaySchedule.clock($0))から" },
             "部屋で約" + DurationText.text(minutes: step.leaveMinutes - step.startMinutes)]
                .compactMap(\.self).joined(separator: " ・ ")
        // 預けた所と同じなので、くり返さない。
        case .lockerPickUp, .rest, .eat, .next: nil
        }
    }

    @ViewBuilder private var luggage: some View {
        if step.kind == .lockerDrop {
            SceneEvidenceRow(symbol: "questionmark.circle", title: "空きは未確認")
        } else if step.kind == .dropLuggage {
            if case .checked(let fact) = option.luggage {
                LuggageFactDetail(fact: fact).padding(.top, 4)
            } else if let caption = option.luggageCaption {
                SceneEvidenceRow(symbol: "ellipsis.circle", title: caption)
            } else if step.isUnknown {
                SceneEvidenceRow(symbol: "questionmark.circle", title: "預けられるかは未確認")
            }
        }
    }
}
