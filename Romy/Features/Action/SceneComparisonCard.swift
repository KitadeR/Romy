import SwiftUI

/// 地図の下に重ねる案の一覧。横に送らなくても、すべての案を一度に見比べられる。
struct SceneComparisonCard: View {
    let model: ActionSceneModel
    let input: SceneInput
    let selectedID: String
    /// 一覧に使える高さ。超える分だけ、一覧の中で縦に送る。
    let maxListHeight: CGFloat
    let onSelect: (String) -> Void
    let onOpen: (String) -> Void
    let onRefine: (ActionSceneModel.Refinement) -> Void
    @State private var listHeight: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 8)
                    refinements
                }
                VStack(alignment: .leading, spacing: 8) {
                    title
                    refinements
                }
            }
            .padding(.leading, 8)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(model.ways.enumerated()), id: \.element.id) { index, option in
                        SceneWayRow(
                            option: option, isSelected: option.id == selectedID,
                            hasHeavyLuggage: input.hasHeavyLuggage, wish: model.wish(for: option),
                            position: model.ways.count > 1 ? "候補\(model.ways.count)件中\(index + 1)件目" : ""
                        ) {
                            // 選んである行をもう一度押したときは、ボタンと同じように詳細へ進む。
                            if option.id == selectedID { onOpen(option.id) } else { onSelect(option.id) }
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(max(listHeight, 1), maxListHeight))
            SceneMainButton(title: "この案を見る") { onOpen(selectedID) }
                .padding(.horizontal, 8)
        }
        .padding(.horizontal, 14)
        .padding(.top, 16)
        .padding(.bottom, 20)
        // 影は面だけに付ける。全体に付けると、中の文字やボタンにも影が出る。
        .background {
            RoundedRectangle(cornerRadius: 38).fill(Theme.surface)
                .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private var title: some View {
        Text("\(model.ways.count)つの案")
            .font(Theme.jp(18, .bold))
            .foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private var refinements: some View {
        HStack(spacing: 8) {
            Button("もっと近く") { onRefine(.closer) }
            Button("ほかの候補") { onRefine(.others) }
        }
        .font(Theme.jp(13, .medium))
        .foregroundStyle(Theme.ink)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .fixedSize()
        .disabled(model.isRefining)
    }
}
