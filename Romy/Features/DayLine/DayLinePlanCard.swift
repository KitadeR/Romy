import SwiftUI

/// 線の上に並ぶ、このあとの予定。
struct DayLinePlanCard: View {
    let number: Int
    let color: Color
    let title: String
    let kind: PlanKind

    var body: some View {
        HStack(spacing: 12) {
            DayLineBadge(number: number, color: color)
            Text(title)
                .font(Theme.jp(16, .bold))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let label = kind.label {
                Text(label)
                    .font(Theme.jp(11, .bold))
                    .foregroundStyle(Theme.ink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.fill))
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 52)
        .modifier(DayLineCard())
    }
}

/// 線の上のカードの枠。
struct DayLineCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: 18).fill(.white))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line, lineWidth: 1))
    }
}
