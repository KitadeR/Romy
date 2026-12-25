import MapKit
import SwiftUI

/// 確認の根拠を自分で見に行くためのボタン。公式ページと、写真のあるAppleマップの店カード。
struct SceneSourceButtons: View {
    let place: ProposalPlace
    /// 品の記載があったページ。
    let wishSource: URL?
    /// 営業時間を確かめたページ。
    let hoursSource: URL?
    @Environment(\.openURL) private var openURL
    @State private var appleCard: AppleCardItem?

    private struct AppleCardItem: Identifiable {
        let item: MKMapItem
        var id: ObjectIdentifier { ObjectIdentifier(item) }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(alignment: .leading, spacing: 8) { buttons }
        }
        .font(Theme.jp(13, .medium)).buttonStyle(.glass).tint(Theme.ink)
        .sheet(item: $appleCard) { card in
            AppleMapItemDetail(item: card.item) { appleCard = nil }
                .presentationDetents([.medium, .large])
        }
    }

    @ViewBuilder private var buttons: some View {
        if let wishSource, let hoursSource, wishSource != hoursSource {
            // 別々のページで確かめたときは、どちらの根拠かを選べるようにする。
            Menu("公式ページ", systemImage: "safari") {
                Button("品の記載") { openURL(wishSource) }
                Button("営業時間") { openURL(hoursSource) }
            }
            .frame(minHeight: 44)
        } else if let source = wishSource ?? hoursSource {
            Button("公式ページ", systemImage: "safari") { openURL(source) }.frame(minHeight: 44)
        }
        if place.placeID != nil {
            Button("写真", systemImage: "photo", action: openAppleCard).frame(minHeight: 44)
                .accessibilityLabel("写真、Appleマップの店の案内を開く")
        }
    }

    private func openAppleCard() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        Task {
            if let item = await PlacePhotos.mapItem(of: place) { appleCard = AppleCardItem(item: item) }
        }
    }
}
