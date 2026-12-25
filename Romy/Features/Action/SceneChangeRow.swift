import SwiftUI

/// 旅程の変わる所の1行。足す予定だけを濃くし、ほかの予定と見分けられるようにする。
struct SceneChangeRow: View {
    let item: SceneChanges.Item

    @Environment(\.dynamicTypeSize) private var typeSize

    private var isAdded: Bool { item.kind == .adds }

    var body: some View {
        HStack(alignment: typeSize.isAccessibilitySize ? .top : .center, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(isAdded ? .white : Theme.ink)
                .frame(width: 30, height: 30)
                .background(Circle().fill(isAdded ? Theme.ink : Theme.fill))
                .accessibilityHidden(!isAdded)
                .accessibilityLabel("足す")
            VStack(alignment: .leading, spacing: 1) {
                Text(item.title).font(Theme.jp(16, isAdded ? .bold : .medium))
                Text(item.detail).font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                // 横に置くと、大きな文字では予定の名前が細く折り返してしまう。
                if typeSize.isAccessibilitySize { time }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !typeSize.isAccessibilitySize { time }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var time: some View {
        if let minutes = item.minutes {
            Text(DaySchedule.clock(minutes))
                .font(Theme.latin(14, isAdded ? .bold : .medium))
                .monospacedDigit()
        }
    }

    private var symbol: String {
        switch item.kind {
        case .adds: "plus"
        case .ends: "stop.fill"
        case .keeps(isFixed: true): "lock.fill"
        case .keeps(isFixed: false): "calendar"
        case .undecided: "arrow.right"
        }
    }
}
