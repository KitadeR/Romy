import Testing
@testable import Romy

/// 探す前に聞くこと。
struct SceneQuestionTests {
    @Test func eachButtonAsksOnlyWhatItNeeds() {
        #expect(SceneQuestion.first(for: [.tired], canReadNote: true) == .walk)
        #expect(SceneQuestion.first(for: [.hungry], canReadNote: true) == .food)
        #expect(SceneQuestion.first(for: [.heavyLuggage], canReadNote: true) == nil)
        // 一言を読み取れない端末では、書いてもらっても使えない。
        #expect(SceneQuestion.first(for: [.hungry], canReadNote: false) == nil)
    }

    /// 「休む」に「何か食べる」を足したときだけ、範囲のあとに食べたいものを聞く。
    @Test func foodIsAskedAfterTheRangeOnlyWhenAdded() {
        #expect(SceneQuestion.afterWalk(extras: [.hungry], canReadNote: true) == .foodAfterWalk)
        #expect(SceneQuestion.afterWalk(extras: [.hungry, .heavyLuggage], canReadNote: true) == .foodAfterWalk)
        #expect(SceneQuestion.afterWalk(extras: [.heavyLuggage], canReadNote: true) == nil)
        #expect(SceneQuestion.afterWalk(extras: [], canReadNote: true) == nil)
        #expect(SceneQuestion.afterWalk(extras: [.hungry], canReadNote: false) == nil)
    }

    @Test func theConditionsCanAlwaysBeChanged() {
        #expect(SceneQuestion.editing([.hungry], canReadNote: true) == .food)
        #expect(SceneQuestion.editing([.hungry], canReadNote: false) == .walk)
        #expect(SceneQuestion.editing([.heavyLuggage], canReadNote: true) == .walk)
        #expect(SceneQuestion.editing([.tired, .hungry], canReadNote: true) == .walk)
    }
}
