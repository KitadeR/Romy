import SwiftUI

/// 確かめた事実と、まだ分からないことを同じ形で見せる行。
/// 確認できたものだけに背景を敷き、色だけに頼らず記号と言葉でも区別する。
struct SceneEvidenceRow: View {
    let symbol: String
    let title: String
    var detail: String?
    var isConfirmed = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).font(.footnote.bold()).accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 8) { texts.lineLimit(1) }
                VStack(alignment: .leading, spacing: 2) { texts }
            }
        }
        .foregroundStyle(isConfirmed ? Theme.ink : Theme.actionSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, isConfirmed ? 12 : 0)
        .padding(.vertical, isConfirmed ? 9 : 2)
        .background(isConfirmed ? Theme.fill : .clear, in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var texts: some View {
        Text(title).font(Theme.jp(13, isConfirmed ? .bold : .medium))
        if let detail {
            Text(detail).font(Theme.jp(13)).foregroundStyle(isConfirmed ? Theme.ink.opacity(0.75) : Theme.actionSecondary)
        }
    }
}

extension SceneEvidenceRow {
    /// 希望の品。詳細では、見つからなかったのか読んでいないのかまで伝える。
    init(wish: WishMark, explains: Bool = false) {
        switch wish {
        case let .written(name, _):
            self.init(symbol: "checkmark", title: name, detail: "公式ページに記載", isConfirmed: true)
        case let .unconfirmed(item, wasRead):
            let reason = wasRead ? "公式ページに記載が見つかりませんでした" : "公式ページは確認していません"
            self.init(symbol: "questionmark.circle", title: "\(item)があるかは未確認", detail: explains ? reason : nil)
        }
    }
}
