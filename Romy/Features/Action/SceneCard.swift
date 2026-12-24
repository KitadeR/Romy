import SwiftUI

/// 地図の下に重ねる質問のカード。質問ごとに題名と余白をそろえる。
struct SceneCard<Content: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(Theme.jp(24, .bold)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(detail).font(Theme.jp(14)).foregroundStyle(Theme.actionSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            content()
        }
        .padding(24)
        // 影は面だけに付ける。全体に付けると、中の文字やボタンにも影が出る。
        .background {
            RoundedRectangle(cornerRadius: 38).fill(Theme.surface)
                .shadow(color: .black.opacity(0.12), radius: 14, y: 4)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }
}
