import SwiftUI

/// 線の左の時刻。始まりを上、終わりを下に置く。外で見る画面なので、旅程より濃い灰色にして読みやすくする。
struct DayLineTimes: View {
    let start: Int
    var end: Int?
    var isFixed = false
    /// 時刻を決めていなくても、読む順番の手がかりになるときは濃くする。
    var isStrong = false

    private var isDark: Bool { isFixed || isStrong }

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 2) {
                if isFixed { Image(systemName: "lock.fill").font(.system(size: 8)) }
                Text(DaySchedule.clock(start))
            }
            .font(Theme.latin(12, isDark ? .bold : .medium))
            .foregroundStyle(isDark ? Theme.ink : Theme.actionSecondary)
            if let end {
                Text(DaySchedule.clock(end))
                    .font(Theme.latin(11, .medium))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(width: TimeLineLayout.timeWidth, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(DaySchedule.clock(start) + (end.map { "から" + DaySchedule.clock($0) } ?? ""))
    }
}
