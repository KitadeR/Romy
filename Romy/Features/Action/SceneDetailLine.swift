import SwiftUI

/// 案の詳細。ホームと同じ縦の線に、預ける所・休む所・次の予定を時刻の順に並べる。
/// とどまる間は実線、歩く間は点線にし、確かめたことと未確認は、それぞれの場所のカードの中に書く。
struct SceneDetailLine: View {
    let model: ActionSceneModel
    let option: SceneOption
    let input: SceneInput
    let hoursAllowed: Bool
    let onAllowHours: () -> Void

    private var way: SceneWay { option.way }

    private var nextPlan: ItineraryItemSnapshot? {
        model.request.ahead(nowMinutes: input.nowMinutes)?.next
    }

    /// 確かめられた営業時間を見せているときだけ、調べ方を伝える。
    private var showsAINote: Bool {
        way.steps.contains { $0.kind.isSeated && model.freshHours(at: $0.place)?.status == "official" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TimeLineLayout.reach) {
            SceneDetailHeader(way: way, dayColor: Theme.dayColor(model.request.day))
            ForEach(Array(way.steps.enumerated()), id: \.offset) { index, step in
                if step.walkBeforeMinutes > 0 {
                    note(walkText(step))
                }
                if step.kind == .next {
                    next
                } else {
                    stop(step, isFirstSeat: index == way.steps.firstIndex { $0.kind == .rest || $0.kind == .eat })
                }
            }
            // 場所のない予定へは道を調べられないので、着く時刻を出さずに、入っていない分を伝える。
            if !way.endsAtPlan, nextPlan != nil {
                note("移動の時間は入っていません")
                next
            }
            if showsAINote {
                Text("営業時間はAIが公式ページを読んで確認。変わることがあります。")
                    .font(Theme.jp(12))
                    .foregroundStyle(Theme.actionSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stop(_ step: SceneStep, isFirstSeat: Bool) -> some View {
        HStack(alignment: .top, spacing: TimeLineLayout.rowSpacing) {
            DayLineTimes(start: step.startMinutes, end: step.kind.isSeated ? step.leaveMinutes : nil, isStrong: true)
                // 1行だけのカードは文字が上下の中央に来るので、時刻もその高さに合わせる。
                .padding(.top, step.kind == .lockerPickUp ? 18 : 16)
            if step.kind == .rest || step.kind == .eat {
                SceneSeatCard(
                    step: step, letter: isFirstSeat ? option.id : nil,
                    pictureHeight: way.luggageDrop == nil ? 150 : 96,
                    wish: isFirstSeat ? model.wish(for: option) : nil, wishSource: model.wishSource(at: step.place),
                    hours: model.freshHours(at: step.place),
                    isCheckingHours: model.checkingHours.contains(step.place.scenePlaceKey),
                    hoursAllowed: hoursAllowed, onAllowHours: onAllowHours
                )
            } else {
                SceneStopCard(step: step, option: option, checkInMinutes: input.stay?.checkInMinutes)
            }
        }
        .background { TimeLine(style: .solid(Theme.ink)) }
    }

    @ViewBuilder private var next: some View {
        if let nextPlan {
            HStack(alignment: .top, spacing: TimeLineLayout.rowSpacing) {
                DayLineTimes(
                    start: input.endMinutes, end: input.endMinutes + nextPlan.durationMinutes,
                    isFixed: nextPlan.fixedStartMinutes != nil
                )
                .padding(.top, 9)
                DayLinePlanCard(
                    number: (model.request.plans.firstIndex { $0.id == nextPlan.id } ?? 0) + 1,
                    color: Theme.dayColor(model.request.day), title: nextPlan.title,
                    kind: PlanKind(rawValue: nextPlan.kindRaw) ?? .other
                )
                .accessibilityElement(children: .combine)
            }
            .background { TimeLine(style: .gray) }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Theme.jp(13, .medium))
            .foregroundStyle(Theme.actionSecondary)
            .padding(.leading, 14)
            .frame(minHeight: 24)
            .modifier(OnDayLine(style: .dotted(Theme.ink)))
    }

    private func walkText(_ step: SceneStep) -> String {
        let walk = "徒歩\(step.walkBeforeMinutes)分"
        guard step.kind == .next else { return walk }
        if way.slackMinutes < 0 { return "\(walk) ・ \(way.shortfallMinutes)分遅れます" }
        return way.slackMinutes == 0 ? "\(walk) ・ ちょうどに着く" : "\(walk) ・ \(way.slackMinutes)分前に着く"
    }
}
