import SwiftUI

/// 「どこまで歩ける？」。範囲と追加の条件はどちらを先に押してもよく、下のボタンを押すまで探さない。
struct WalkRangeCard: View {
    let options: [WalkRange]
    let selected: WalkRange
    @Binding var strength: TiredStrength
    @Binding var extras: Set<ActionState>
    /// このあとに食べたいものも聞くか。
    let asksFood: Bool
    let onNext: () -> Void

    var body: some View {
        SceneCard(title: "どこまで歩ける？",
                  detail: selected.strength.searchNote(withLuggage: extras.contains(.heavyLuggage))) {
            HStack(alignment: .lastTextBaseline, spacing: 4) {
                ForEach(options) { range in
                    WalkRangeButton(range: range, isSelected: range == selected) { strength = range.strength }
                }
            }
            .frame(minHeight: 66, alignment: .bottom)
            .sensoryFeedback(.selection, trigger: strength)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chips }
                VStack(alignment: .leading, spacing: 8) { chips }
            }
            SceneMainButton(title: asksFood ? "次へ" : selected.searchTitle, action: onNext)
        }
    }

    @ViewBuilder private var chips: some View {
        AddConditionChip(title: "荷物も預ける", isOn: extras.contains(.heavyLuggage)) { toggle(.heavyLuggage) }
        AddConditionChip(title: "何か食べる", isOn: extras.contains(.hungry)) { toggle(.hungry) }
    }

    private func toggle(_ state: ActionState) {
        extras.formSymmetricDifference([state])
    }
}
