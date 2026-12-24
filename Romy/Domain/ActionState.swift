import Foundation

/// 今したいこと。ホームの「休む」「食べる」「荷物を預ける」から選び、重ねて選べる。
enum ActionState: String, CaseIterable, Hashable {
    case tired, heavyLuggage, hungry

    var label: String {
        switch self {
        case .tired: "休む"
        case .heavyLuggage: "荷物を預ける"
        case .hungry: "食べる"
        }
    }
}

/// 休むときに、どこまで歩けるか。画面では疲れの強さではなく、歩く分数で聞く（`WalkRange`）。
/// 段と数字は仮で、使いながら変える。
enum TiredStrength: Int, CaseIterable, Comparable {
    case little, quite, very, cannotWalk

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// One way, from where the person is; nil keeps the usual limit (`WalkLimit`).
    var oneWayCapMinutes: Int? {
        switch self {
        case .little: nil
        case .quite: 7
        case .very: 4
        case .cannotWalk: 3
        }
    }

    /// Places added to the day, not counting the plans already in it (the stay, the next plan).
    var maxAddedPlaces: Int {
        switch self {
        case .little, .quite: 2
        case .very, .cannotWalk: 1
        }
    }

    /// 「今いる近くで座って休む案だけ」: the rest is looked for near where the person is, never near the stay.
    var restsNearHereOnly: Bool { self == .cannotWalk }

    /// 範囲を選んだときに、何を探すかを1行で伝える。
    func searchNote(withLuggage: Bool) -> String {
        switch self {
        case .little: "いつもの範囲で探します"
        case .quite: "座れる所を先に探します"
        // 荷物も預けるときは預け先にも寄るので、「だけ」とは書かない。
        case .very: withLuggage ? "座れる所と、預けられる所を探します" : "座れる所だけを探します"
        case .cannotWalk: "今いる近くで、座って休む所を探します"
        }
    }
}
