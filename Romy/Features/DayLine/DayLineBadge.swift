import SwiftUI

/// 予定の番号。旅程と地図の番号と同じ数・同じ色にする。
struct DayLineBadge: View {
    let number: Int
    let color: Color

    var body: some View {
        Text("\(number)")
            .font(Theme.latin(12, .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(color))
            .accessibilityHidden(true)
    }
}
