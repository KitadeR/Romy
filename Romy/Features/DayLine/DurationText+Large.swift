import SwiftUI

extension DurationText {
    /// 数字を大きく、単位を小さくして、長さが最初に目に入るようにする。
    static func large(minutes: Int, number: CGFloat = 44, unit: CGFloat = 24) -> Text {
        let (hours, rest) = DaySchedule.lengthParts(minutes)
        func part(_ value: Int, _ name: String) -> Text {
            Text("\(Text("\(value)").font(Theme.latin(number, .bold)))\(Text(name).font(Theme.jp(unit, .bold)))")
        }
        if hours == 0 { return part(rest, "分") }
        if rest == 0 { return part(hours, "時間") }
        return Text("\(part(hours, "時間"))\(part(rest, "分"))")
    }
}
