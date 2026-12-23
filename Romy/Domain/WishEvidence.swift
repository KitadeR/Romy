import Foundation

/// 希望の品（「抹茶」）が、店の公式ページに書かれていたか。
/// 書かれていないことは「無い」ではないので、見つからない店は未確認として扱う。
struct WishEvidence: Codable, Equatable {
    let status: String
    /// ページに書かれていた品の名前（「抹茶パフェ」）。文の中だけにあったときはnil。
    let phrase: String?
    let url: String?

    /// 出典のページを開けるときだけ根拠にする。
    var isWritten: Bool { status == "written" && source != nil }

    var source: URL? {
        guard let url, let page = URL(string: url), ["https", "http"].contains(page.scheme) else { return nil }
        return page
    }
}

/// 希望の言葉から、店にあるかを確かめる品だけを取り出す。
enum WishItem {
    /// 店の種類の言葉。地図の検索がその種類の店を返すので、品として確かめる意味がない。
    private static let kinds: Set<String> = [
        "カフェ", "喫茶", "喫茶店", "コーヒー", "レストラン", "食堂", "定食", "パン屋", "ベーカリー", "パン", "居酒屋"
    ]
    /// 品を絞らない言葉。「抹茶のスイーツ」のまま探すと、「抹茶パフェ」と書いた店を見落とす。
    private static let general = [
        "のお店", "の店", "専門店", "お店", "屋さん", "スイーツ", "デザート", "甘いもの", "お菓子", "おやつ",
        "食べ物", "飲み物", "料理", "ランチ", "ごはん", "ご飯", "カフェ", "もの", "系", "の"
    ]
    private static let adjectives = ["美味しい", "おいしい", "冷たい", "温かい", "あたたかい", "軽い", "甘い"]

    static func item(in query: String?) -> String? {
        guard var text = query?.trimmingCharacters(in: .whitespacesAndNewlines), !kinds.contains(text) else { return nil }
        if let word = adjectives.first(where: text.hasPrefix), !general.contains(text) {
            text = String(text.dropFirst(word.count))
        }
        while let word = general.first(where: text.hasSuffix) {
            let rest = String(text.dropLast(word.count))
            if rest.isEmpty { return nil }
            // 「魚料理」の「魚」のような1文字は、無関係な言葉の中にも見つかるため切り離さない。
            if rest.count == 1 { break }
            text = rest
        }
        guard !kinds.contains(text), (2...20).contains(text.count) else { return nil }
        return text
    }
}

/// 店の名前と希望の品を中継へ送ってよいか。営業時間の確認とは送る内容が違うので、別に尋ねる。
enum WishConsent {
    static let key = "romy.scene.wishConsent"
}
