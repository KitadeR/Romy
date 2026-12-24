import SwiftUI

/// 範囲の数字。選んだ数字だけを大きくし、下線を付けて色以外でも分かるようにする。
struct WalkRangeButton: View {
    let range: WalkRange
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            label
                .foregroundStyle(isSelected ? Theme.ink : Theme.actionSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.bottom, 8)
                .overlay(alignment: .bottom) {
                    Capsule().fill(Theme.ink).frame(height: 3).opacity(isSelected ? 1 : 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .bottom)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: isSelected)
        .accessibilityLabel(range.summary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var label: Text {
        if range.isNearby { return Text(range.summary).font(Theme.jp(isSelected ? 22 : 16, .bold)) }
        let number = Text("\(range.minutes)").font(Theme.latin(isSelected ? 44 : 24, .bold))
        let unit = Text("分").font(Theme.jp(isSelected ? 20 : 13, .bold))
        return Text("\(number)\(unit)")
    }
}
