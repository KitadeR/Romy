import SwiftUI

/// 足せる条件。まだ足していないものは点線と＋、足したものは黒と✓で見せる。
struct AddConditionChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isOn ? "checkmark" : "plus").font(.system(size: 13, weight: .bold))
                Text(title).font(Theme.jp(14, .bold))
            }
            .foregroundStyle(isOn ? .white : Theme.ink)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(isOn ? Theme.ink : Theme.surface, in: .capsule)
            .overlay {
                if !isOn {
                    Capsule().strokeBorder(Theme.faint, style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
