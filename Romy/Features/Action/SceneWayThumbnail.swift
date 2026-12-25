import SwiftUI

/// 一覧の行に付ける小さな写真。左上の文字で、地図のピンと結び付ける。
struct SceneWayThumbnail: View {
    let option: SceneOption
    let isSelected: Bool
    @State private var picture = LookAroundPictureModel()

    private static let side: CGFloat = 60
    /// 写真は場所ごとに一度だけ取って使い回すので、詳細の大きさに合わせて頼む。
    private static let pictureSize = CGSize(width: 600, height: 300)

    var body: some View {
        Group {
            if let place = option.way.seatPlace {
                content(place)
                    .task(id: LookAroundPictureModel.key(for: place)) {
                        await picture.load(place, size: Self.pictureSize)
                    }
            } else {
                symbol(option.way.steps.first?.kind ?? .next)
            }
        }
        .frame(width: Self.side, height: Self.side)
        .clipShape(.rect(cornerRadius: 14))
        .overlay(alignment: .topLeading) {
            SceneLetter(id: option.id, isFilled: isSelected)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .offset(x: -5, y: -5)
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func content(_ place: ProposalPlace) -> some View {
        switch picture.phase(for: place) {
        case .loading: Theme.rangeFill.modifier(Shimmer())
        case let .available(image): Image(uiImage: image).resizable().scaledToFill()
        case .unavailable: symbol(option.way.seatKind)
        }
    }

    private func symbol(_ kind: SceneStep.Kind) -> some View {
        Image(systemName: kind.pictureSymbol)
            .font(.system(size: 22))
            .foregroundStyle(Theme.actionSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.fill)
    }
}
