import SwiftUI

/// 時刻のない行を予定のカードと同じ位置から始め、左に線を通す。
struct OnDayLine: ViewModifier {
    let style: TimeLineStyle

    func body(content: Content) -> some View {
        content
            .padding(.leading, TimeLineLayout.timeWidth + TimeLineLayout.rowSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { TimeLine(style: style) }
    }
}
