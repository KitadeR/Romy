import SwiftUI

/// カードの主ボタン。押すまで探し始めないので、押すと何が起きるかを文字で書く。
struct SceneMainButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        } label: {
            Text(title)
                .font(Theme.jp(17, .bold))
                .contentTransition(.numericText())
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.capsule)
        // 高さはガラスのボタンの標準に任せる。文字にも高さを付けると、余白が二重になって太くなる。
        .buttonSizing(.flexible)
        .controlSize(.large)
        .tint(Theme.ink)
    }
}
