import SwiftUI

/// 主ボタンと並べる、もう一つの選択肢。形と高さは主ボタンにそろえる。
struct SceneSecondaryButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        } label: {
            Text(title)
                .font(Theme.jp(17, .bold))
                .foregroundStyle(Theme.ink)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        // 高さはガラスのボタンの標準に任せる。文字にも高さを付けると、余白が二重になって太くなる。
        .buttonSizing(.flexible)
        .controlSize(.large)
    }
}
