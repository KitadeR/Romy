import Foundation

/// 探す前に聞くこと。荷物を預けるだけなら、聞かずに探し始める。
enum SceneQuestion {
    /// 「どこまで歩ける？」
    case walk
    /// 「何が食べたい？」
    case food
    /// 「休む」に「何か食べる」を足したときの「何が食べたい？」。歩ける範囲は選び終えている。
    case foodAfterWalk

    /// ホームで押したボタンに合わせた最初の質問。一言を端末内で読み取れないときは、書いてもらっても使えないので聞かない。
    static func first(for states: Set<ActionState>, canReadNote: Bool) -> SceneQuestion? {
        if states.contains(.tired) { return .walk }
        return states == [.hungry] && canReadNote ? .food : nil
    }

    /// 歩ける範囲の次に聞くこと。なければ探し始める。
    static func afterWalk(extras: Set<ActionState>, canReadNote: Bool) -> SceneQuestion? {
        extras.contains(.hungry) && canReadNote ? .foodAfterWalk : nil
    }

    /// 案を見たあとに条件を変えるときの質問。食べる以外は、歩く範囲と一緒に変えられる画面へ戻す。
    static func editing(_ states: Set<ActionState>, canReadNote: Bool) -> SceneQuestion {
        first(for: states, canReadNote: canReadNote) ?? .walk
    }
}
