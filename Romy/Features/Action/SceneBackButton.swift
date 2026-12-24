import SwiftUI

/// 前の質問に戻る。閉じるボタンと左右でそろえる。
struct SceneBackButton: View {
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        } label: {
            // 矢印は×より細く、そのままだと円が小さくなる。×の大きさを借りてそろえる。
            Image(systemName: "xmark").hidden().overlay { Image(systemName: "chevron.left") }
        }
        .accessibilityLabel("戻る")
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Theme.ink)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .frame(minWidth: 44, minHeight: 44)
    }
}
