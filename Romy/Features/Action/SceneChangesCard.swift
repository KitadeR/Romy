import SwiftUI

/// 案の詳細に重ねて、旅程のどこが変わるかだけを確かめるカード。順番と歩く時間は、後ろの詳細で見たばかりなので
/// くり返さない。「旅程に入れる」を押すまで、旅程は変わらない。
struct SceneChangesCard: View {
    let changes: SceneChanges
    let problem: SceneApply.Problem?
    let onApply: () -> Void
    let onSearchAgain: () -> Void
    let onLeave: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var listHeight: CGFloat = 320
    @State private var footerHeight: CGFloat = 80

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    Text(headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    SceneCloseButton { dismiss() }
                }
                ForEach(Array(changes.items.enumerated()), id: \.offset) { _, item in
                    SceneChangeRow(item: item)
                }
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { listHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footerHeight = $0 }
        }
        .presentationDetents([.height(listHeight + footerHeight)])
        .presentationBackground(Theme.surface)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let problem {
                Text(problem.message)
                    .font(Theme.jp(13, .bold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // 押しても入らないと分かっているときは、同じボタンを残さず、次にできることに変える。
            switch problem {
            case .tooLate: SceneMainButton(title: "もう一度探す", action: onSearchAgain)
            case .changed: SceneMainButton(title: "閉じて旅程に戻る", action: onLeave)
            case .doesNotFit, .saveFailed, nil: SceneMainButton(title: "旅程に入れる", action: onApply)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 20)
        .padding(.bottom, 8)
        // 大きな文字で行が収まらないとき、送った行がボタンの下に透けないようにする。
        .background(Theme.surface)
    }

    /// 件数を大きくして、いくつ変わるかが最初に目に入るようにする。
    private var headline: AttributedString {
        var text = AttributedString(changes.headline)
        text.font = Theme.jp(18, .bold)
        for index in text.characters.indices where text.characters[index].isNumber {
            text[index..<text.characters.index(after: index)].font = Theme.latin(32, .bold)
        }
        return text
    }
}
