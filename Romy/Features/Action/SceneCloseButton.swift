import SwiftUI

/// 質問・検索中・案の画面で同じ位置に置く。画面が進んでも、押す場所を探さずに済むようにする。
struct SceneCloseButton: View {
    /// 案の画面では条件のボタンと並ぶので、その高さの中央に合わせる。
    static let insets = EdgeInsets(top: 17, leading: 12, bottom: 12, trailing: 12)

    let action: () -> Void

    var body: some View {
        Button("閉じる", systemImage: "xmark") {
            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
            action()
        }
        .labelStyle(.iconOnly)
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(Theme.ink)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .frame(minWidth: 44, minHeight: 44)
    }
}
