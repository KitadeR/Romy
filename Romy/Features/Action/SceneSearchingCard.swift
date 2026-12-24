import SwiftUI

/// 探している間の進み具合。公式ページを読むときは、読み終えた件数も見せる。
struct SceneSearchingCard: View {
    let title: String
    let detail: String
    let progress: WishProgress?
    /// 見つかった案の数。まだ探している間はnil。
    let foundCount: Int?

    private var headline: String {
        if let foundCount { return "\(foundCount)つの案が見つかりました" }
        return progress.map { "\($0.item)のある店を探しています" } ?? title
    }

    private var caption: String {
        if foundCount != nil { return "地図で見比べられます" }
        return progress.map { "近くの\($0.reading)件の公式ページを確認中" } ?? detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(headline).font(Theme.jp(17, .bold))
            Text(caption)
                .font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
            if foundCount == nil, let progress {
                ProgressView(value: Double(progress.finished.count), total: Double(progress.reading))
                    .tint(Theme.ink)
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 20).fill(Theme.surface)
                .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        }
        .accessibilityElement(children: .combine)
        .padding(.horizontal, 32)
        .padding(.bottom, 8)
    }
}
