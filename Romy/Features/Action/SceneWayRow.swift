import SwiftUI

/// 比べる案の1行。どの行も同じ位置に、店・休める長さ・歩く時間を置き、上下に見比べられるようにする。
struct SceneWayRow: View {
    let option: SceneOption
    let isSelected: Bool
    /// 荷物を預けたいときだけ、預けない案にもそのことを書く。
    let hasHeavyLuggage: Bool
    var wish: WishMark?
    /// 「候補3件中1件目」。画面では並びで分かるので、読み上げにだけ使う。
    let position: String
    let action: () -> Void

    private var way: SceneWay { option.way }
    private var name: String { way.seatPlace?.name ?? way.steps.first?.title ?? way.reason.headline }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                SceneWayThumbnail(option: option, isSelected: isSelected)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name)
                        .font(Theme.jp(14, .bold))
                        .accessibilityLabel("\(option.id)案、\(name)")
                        .modifier(NameLines())
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) { length; walk }
                        VStack(alignment: .leading, spacing: 0) { length; walk }
                    }
                    if !way.fits {
                        Text("\(way.shortfallMinutes)分足りません").font(Theme.jp(13, .bold))
                    }
                    luggage
                    if let wish { SceneEvidenceRow(wish: wish, hasBand: false) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Theme.ink)
            .padding(10)
            .background {
                if isSelected {
                    RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.ink, lineWidth: 2)
                }
            }
            .contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(position)
        .accessibilityHint(isSelected ? "この案の詳細を表示" : "この案の道を地図に表示")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var length: some View {
        way.lengthTitle(number: 24, unit: 14, word: 14).lineLimit(1).minimumScaleFactor(0.7)
    }

    private var walk: some View {
        Text("徒歩\(way.walkMinutes)分").font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
    }

    @ViewBuilder private var luggage: some View {
        if let drop = way.luggageDrop {
            if drop.kind == .lockerDrop {
                SceneEvidenceRow(symbol: "lock.fill", title: "ロッカーに預ける", detail: "空きは未確認",
                                 isConfirmed: true, hasBand: false)
            } else {
                SceneEvidenceRow(
                    symbol: "suitcase.rolling.fill", title: "宿に預ける",
                    detail: option.luggageCaption ?? (drop.isUnknown ? "預けられるかは未確認" : "預けられます"),
                    isConfirmed: true, hasBand: false
                )
            }
        } else if hasHeavyLuggage {
            SceneEvidenceRow(
                symbol: "suitcase.rolling",
                title: way.steps.contains { $0.kind == .checkIn } ? "荷物は宿まで持つ" : "荷物は持ったまま"
            )
        }
    }
}

/// ふだんは店名を1行に収めて行の高さをそろえ、文字を大きくしているときは続きも見せる。
private struct NameLines: ViewModifier {
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        content.lineLimit(typeSize.isAccessibilitySize ? nil : typeSize > .xLarge ? 2 : 1)
    }
}
