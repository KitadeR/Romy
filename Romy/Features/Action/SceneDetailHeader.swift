import SwiftUI

/// 詳細の先頭。ホームの空き時間と同じ大きさで、この案で休める長さを出す。
struct SceneDetailHeader: View {
    let way: SceneWay
    let dayColor: Color

    /// 宿で休む時間は食事に含めない。
    private var isMealOnly: Bool {
        way.steps.contains { $0.kind == .eat } && !way.steps.contains { $0.kind == .rest || $0.kind == .checkIn }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TimeLineLayout.reach) {
            HStack(alignment: .center, spacing: TimeLineLayout.rowSpacing) {
                Text("いま")
                    .font(Theme.jp(12, .bold))
                    .padding(.trailing, 6)
                    .frame(width: TimeLineLayout.timeWidth, alignment: .trailing)
                title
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

    private var title: Text {
        guard way.sitMinutes > 0 else { return Text(way.reason.headline).font(Theme.jp(22, .bold)) }
        let length = DurationText.large(minutes: way.sitMinutes, number: 40, unit: 22)
        return Text("\(length)\(Text(isMealOnly ? " 過ごせる" : " 休める").font(Theme.jp(20, .bold)))")
    }
}
