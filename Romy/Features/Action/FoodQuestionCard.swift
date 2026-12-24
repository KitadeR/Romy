import SwiftUI

/// 「何が食べたい？」。決まっていなくても、そのまま探せる。
struct FoodQuestionCard: View {
    @Binding var note: String
    /// 先に選んだ歩ける範囲。選んでいるときは、歩く時間をもう一度書いてもらわない。
    let range: WalkRange?
    let onSearch: () -> Void

    /// 端末内のモデルが一度に読める長さに収める。
    private static let limit = 300

    private var isEmpty: Bool { note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private var detail: String {
        guard let range else { return "歩ける時間や、使える時間も書けます" }
        return range.isNearby ? "近くの店を探します" : "\(range.summary)の店を探します"
    }

    var body: some View {
        SceneCard(title: "何が食べたい？", detail: detail) {
            TextField(range == nil ? "例：甘いもの、そば、徒歩5分以内" : "例：甘いもの、そば、30分ゆっくり", text: $note, axis: .vertical)
                .font(Theme.jp(16))
                .foregroundStyle(Theme.ink)
                .lineLimit(1...4)
                .padding(16)
                .background(Theme.fill, in: .rect(cornerRadius: 18))
                .accessibilityLabel("食べたいもの")
                .onChange(of: note) { _, value in
                    if value.count > Self.limit { note = String(value.prefix(Self.limit)) }
                }
            SceneMainButton(title: isEmpty ? "決めずに探す" : "これで探す", action: onSearch)
        }
    }
}
