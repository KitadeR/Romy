import SwiftUI

/// 詳細の先頭。ホームの空き時間と同じ大きさで、この案で休める長さを出す。
struct SceneDetailHeader: View {
    let way: SceneWay
    let dayColor: Color

    var body: some View {
        VStack(alignment: .leading, spacing: TimeLineLayout.reach) {
            HStack(alignment: .center, spacing: TimeLineLayout.rowSpacing) {
                Text("いま")
                    .font(Theme.jp(12, .bold))
                    .padding(.trailing, 6)
                    .frame(width: TimeLineLayout.timeWidth, alignment: .trailing)
                way.lengthTitle(number: 40, unit: 22, word: 20)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.leading, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .background { TimeLine(style: .start(dot: dayColor, line: Theme.ink)) }
            VStack(alignment: .leading, spacing: 2) {
                if !way.fits {
                    Text("\(way.shortfallMinutes)分足りません").font(Theme.jp(14, .bold))
                }
                Text("徒歩は合計\(way.walkMinutes)分 ・ 時刻は目安")
                    .font(Theme.jp(14, .medium))
                    .foregroundStyle(Theme.actionSecondary)
            }
            .padding(.leading, 14)
            .modifier(OnDayLine(style: .dotted(Theme.ink)))
        }
    }
}
