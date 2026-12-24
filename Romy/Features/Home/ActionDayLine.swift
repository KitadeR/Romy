import SwiftUI

/// 旅行中のホームに出す今日の線。時刻の列・線・番号は旅程と同じ見せ方にして、旅程で覚えた読み方をそのまま使えるようにする。
/// 枠のあるものは予定、枠のないものは空き時間を表す。
struct ActionDayLine: View {
    let today: ActionToday
    let nowMinutes: Int
    /// ひとつ前の予定からそこまでの移動時間。
    let travelMinutes: (ActionToday.Row) -> Int
    let onOpen: (ItineraryItem) -> Void
    let onToggleDone: (ItineraryItem) -> Void
    let onAsk: (ActionState) -> Void
    let onAddPlans: () -> Void

    private var color: Color { Theme.dayColor(today.day) }

    private var moment: ActionToday.Moment {
        today.moment(at: nowMinutes, travelMinutes: today.now.map(travelMinutes) ?? 0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TimeLineLayout.reach) {
            switch moment {
            case .free(let minutes):
                freeHeader { lengthText(minutes) }
                actions(caption: freeCaption)
                if let next = today.now { planRow(next) }
            case .heading(let minutes):
                if let now = today.now {
                    nowRow(now, note: "\(DaySchedule.clock(now.slot.startMinutes))から ・ あと\(DurationText.text(minutes: minutes))")
                    actions(caption: nil)
                }
            case .during(let left):
                if let now = today.now {
                    nowRow(now, note: duringNote(now, left: left))
                    actions(caption: nil)
                    freeAfterNow
                }
            case .finished:
                freeHeader { headline("今日の予定は終わり") }
                actions(caption: "おつかれさまでした")
                addRow
            case .empty:
                freeHeader { headline("今日は自由な日") }
                actions(caption: "予定はまだ入っていません")
                addRow
            }
            ForEach(today.remaining, id: \.item.id) { planRow($0) }
        }
    }

    // MARK: - 空き時間

    /// 「いま」の丸を大きな文字の真ん中に合わせるため、下の説明とは別の行にする。
    private func freeHeader(@ViewBuilder title: () -> some View) -> some View {
        HStack(alignment: .center, spacing: TimeLineLayout.rowSpacing) {
            Text("いま")
                .font(Theme.jp(12, .bold))
                .foregroundStyle(Theme.ink)
                .padding(.trailing, 6)
                .frame(width: TimeLineLayout.timeWidth, alignment: .trailing)
            title()
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.leading, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .background { TimeLine(style: .progress(color, fraction: 0.5)) }
    }

    private func headline(_ text: String) -> some View {
        Text(text).font(Theme.jp(28, .bold))
    }

    /// 数字を大きく、単位を小さくして、残り時間が最初に目に入るようにする。
    private func lengthText(_ minutes: Int) -> Text {
        let (hours, rest) = DaySchedule.lengthParts(minutes)
        func part(_ value: Int, _ unit: String) -> Text {
            Text("\(Text("\(value)").font(Theme.latin(44, .bold)))\(Text(unit).font(Theme.jp(24, .bold)))")
        }
        if hours == 0 { return part(rest, "分") }
        if rest == 0 { return part(hours, "時間") }
        return Text("\(part(hours, "時間"))\(part(rest, "分"))")
    }

    /// 移動の分まで空いているように読めると遅れるので、移動があるときは書き分ける。
    private var freeCaption: String {
        guard let next = today.now else { return "" }
        let move = travelMinutes(next)
        return move > 0
            ? "\(next.item.title)まで ・ 移動\(DurationText.text(minutes: move))を含む"
            : "\(next.item.title)まで空いています"
    }

    // MARK: - 今の予定

    private func nowRow(_ row: ActionToday.Row, note: String) -> some View {
        HStack(alignment: .top, spacing: TimeLineLayout.rowSpacing) {
            times(row, top: 18)
            HStack(spacing: 0) {
                Button { onOpen(row.item) } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        // 長い名前が2行になっても、番号は1行目の横に置く。
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            badge(row.number).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                            Text(row.item.title)
                                .font(Theme.jp(24, .bold))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(2)
                                .minimumScaleFactor(0.7)
                                .multilineTextAlignment(.leading)
                        }
                        Text(note).font(Theme.jp(14, .medium)).foregroundStyle(Theme.actionSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 14)
                    .padding(.vertical, 16)
                    .contentShape(.rect)
                }
                .accessibilityHint("予定の詳細を開く")
                Button { onToggleDone(row.item) } label: {
                    Circle()
                        .strokeBorder(Theme.ink, lineWidth: 2)
                        .frame(width: 28, height: 28)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .padding(.trailing, 6)
                .accessibilityLabel("\(row.item.title)を済みにする")
            }
            .buttonStyle(.plain)
            .background(RoundedRectangle(cornerRadius: 18).fill(.white).shadow(color: .black.opacity(0.14), radius: 10, y: 4))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.ink, lineWidth: 1))
        }
        .background { TimeLine(style: .progress(color, fraction: row.slot.progress(at: nowMinutes))) }
    }

    private func duringNote(_ row: ActionToday.Row, left: Int?) -> String {
        let end = DaySchedule.clock(row.slot.endMinutes)
        guard let left else { return "\(end)までの予定" }
        return "\(end)まで ・ あと\(DurationText.text(minutes: left))"
    }

    @ViewBuilder
    private var freeAfterNow: some View {
        if let next = today.remaining.first,
           let minutes = today.freeAfterNow(at: nowMinutes, travelMinutes: travelMinutes(next)) {
            Text("空き \(DurationText.text(minutes: minutes))")
                .font(Theme.jp(12, .bold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 30)
                .background(Capsule().fill(Theme.fill))
                .padding(.bottom, 6)
                .modifier(OnDayLine(style: .dotted(color)))
        }
    }

    // MARK: - 行動

    private func actions(caption: String?) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let caption {
                Text(caption)
                    .font(Theme.jp(14, .medium))
                    .foregroundStyle(Theme.actionSecondary)
                    .padding(.leading, 14)
                    .padding(.bottom, 6)
            }
            Button { onAsk(.tired) } label: {
                HStack(spacing: 12) {
                    Image(systemName: "sofa.fill").font(.system(size: 19, weight: .semibold))
                    Text("休む").font(Theme.jp(20, .bold))
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.right").font(.system(size: 16, weight: .semibold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 60)
                .background(RoundedRectangle(cornerRadius: 18).fill(Theme.ink))
                .contentShape(.rect(cornerRadius: 18))
            }
            .accessibilityLabel("休む")
            HStack(spacing: 8) {
                secondary("食べる", symbol: "fork.knife", state: .hungry)
                secondary("荷物を預ける", symbol: "suitcase.fill", state: .heavyLuggage)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .buttonStyle(.plain)
        .accessibilityHint("今の状態に合う過ごし方を探す")
        .padding(.top, caption == nil ? 8 : 0)
        .padding(.bottom, 10)
        .modifier(OnDayLine(style: .dotted(color)))
    }

    private func secondary(_ title: String, symbol: String, state: ActionState) -> some View {
        Button { onAsk(state) } label: {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).frame(height: 20)
                Text(title).font(Theme.jp(15, .bold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 76, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Theme.fill))
            .contentShape(.rect(cornerRadius: 18))
        }
        .accessibilityLabel(title)
    }

    // MARK: - このあとの予定

    private func planRow(_ row: ActionToday.Row) -> some View {
        Button { onOpen(row.item) } label: {
            HStack(alignment: .top, spacing: TimeLineLayout.rowSpacing) {
                times(row, top: 9)
                HStack(spacing: 12) {
                    badge(row.number)
                    Text(row.item.title)
                        .font(Theme.jp(16, .bold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let kind = row.item.kind.label {
                        Text(kind)
                            .font(Theme.jp(11, .bold))
                            .foregroundStyle(Theme.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.fill))
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 52)
                .background(RoundedRectangle(cornerRadius: 18).fill(.white))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Theme.line, lineWidth: 1))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .background { TimeLine(style: .gray) }
    }

    private var addRow: some View {
        DashedAddBox(title: "予定を足す", action: onAddPlans)
            .modifier(OnDayLine(style: .dotted(color)))
    }

    // MARK: - 部品

    /// 外で見る画面なので、旅程より濃い灰色にして読みやすくする。
    private func times(_ row: ActionToday.Row, top: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 3) {
            HStack(spacing: 2) {
                if row.slot.isFixed { Image(systemName: "lock.fill").font(.system(size: 8)).accessibilityHidden(true) }
                Text(DaySchedule.clock(row.slot.startMinutes))
            }
            .font(Theme.latin(12, row.slot.isFixed ? .bold : .medium))
            .foregroundStyle(row.slot.isFixed ? Theme.ink : Theme.actionSecondary)
            Text(DaySchedule.clock(row.slot.endMinutes))
                .font(Theme.latin(11, .medium))
                .foregroundStyle(Theme.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.top, top)
        .frame(width: TimeLineLayout.timeWidth, alignment: .trailing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(DaySchedule.clock(row.slot.startMinutes))から\(DaySchedule.clock(row.slot.endMinutes))"
        )
    }

    private func badge(_ number: Int) -> some View {
        Text("\(number)")
            .font(Theme.latin(12, .bold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(Circle().fill(color))
            .accessibilityHidden(true)
    }
}

/// 時刻のない行を予定のカードと同じ位置から始め、左に線を通す。
private struct OnDayLine: ViewModifier {
    let style: TimeLineStyle

    func body(content: Content) -> some View {
        content
            .padding(.leading, TimeLineLayout.timeWidth + TimeLineLayout.rowSpacing)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { TimeLine(style: style) }
    }
}
