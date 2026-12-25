import MapKit
import SwiftUI

extension SceneWay {
    /// The place the way adds to sit in (a rest or a meal), whose picture leads the card.
    var seatPlace: ProposalPlace? {
        steps.first { $0.kind == .rest || $0.kind == .eat }?.place
    }

    /// Whether that place is a rest or a meal, for the symbol shown where it has no picture.
    var seatKind: SceneStep.Kind {
        steps.first { $0.kind == .rest || $0.kind == .eat }?.kind ?? .rest
    }

    /// 宿で休む時間は食事に含めない。
    var isMealOnly: Bool {
        steps.contains { $0.kind == .eat } && !steps.contains { $0.kind == .rest || $0.kind == .checkIn }
    }

    /// 「1時間21分 休める」。一覧と詳細で同じ言い方にし、数字だけを大きくする。
    func lengthTitle(number: CGFloat, unit: CGFloat, word: CGFloat) -> Text {
        guard sitMinutes > 0 else { return Text(reason.headline).font(Theme.jp(unit, .bold)) }
        let length = DurationText.large(minutes: sitMinutes, number: number, unit: unit)
        return Text("\(length)\(Text(isMealOnly ? " 過ごせる" : " 休める").font(Theme.jp(word, .bold)))")
    }

    /// 荷物を先に手放す案の、預ける場所。
    var luggageDrop: SceneStep? { steps.first { $0.kind == .lockerDrop || $0.kind == .dropLuggage } }
}

/// 案の記号。地図のピンと同じ文字で、どの案かを結び付ける。
struct SceneLetter: View {
    let id: String
    /// 選んでいない案は白くして、選んだ案と見分ける。
    var isFilled = true

    var body: some View {
        Text(id).font(Theme.latin(12, .bold)).foregroundStyle(isFilled ? Theme.surface : Theme.ink)
            .padding(5).frame(minWidth: 22, minHeight: 22)
            .background(isFilled ? Theme.ink : Theme.surface, in: .circle)
            .overlay { if !isFilled { Circle().strokeBorder(Theme.line) } }
            .accessibilityLabel("\(id)案")
    }
}

/// The check under a summary (Figma 23 2版 04): the line, the source tag that opens the page, the date it was
/// checked, the conditions the source writes, and what was not checked.
struct LuggageFactDetail: View {
    let fact: LuggageFact
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(fact.caption).font(Theme.jp(13, .medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let source = fact.sources.first, let url = URL(string: source.url) {
                    Button { openURL(url) } label: {
                        Text(source.official ? "公式" : "ほかの出典").font(Theme.jp(11, .medium))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .foregroundStyle(source.official ? Theme.surface : Theme.ink)
                            .background(source.official ? Theme.ink : Theme.base, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(source.official ? "公式の出典を開く" : "ほかの出典を開く")
                }
                Text(fact.checkedDateText()).font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
            }
            if !fact.conditions.isEmpty {
                Text(fact.conditions.joined(separator: " ・ ")).font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if fact.result == .official || fact.result == .introduced || fact.hasLocker {
                Text("当日に受け付けてもらえるかは確かめていません").font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
            }
            Text("AIが調べた情報です。変わっていることがあります。").font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
        }
        .foregroundStyle(Theme.ink)
    }
}
