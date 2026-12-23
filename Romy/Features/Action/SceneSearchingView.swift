import MapKit
import SwiftUI

/// 案ができるまでの画面。見つけた店を地図に出し、公式ページを読み終えた店から黒くする。
struct SceneSearchingView<Header: View>: View {
    let origin: ProposalPlace
    let radiusMeters: Double
    let progress: WishProgress?
    @ViewBuilder let header: () -> Header

    var body: some View {
        Map(initialPosition: .region(region)) {
            ForEach(progress?.places ?? [], id: \.scenePlaceKey) { place in
                Annotation(place.name, coordinate: place.location.coordinate) {
                    Circle()
                        .fill(progress?.finished.contains(place.scenePlaceKey) == true ? Theme.ink : Theme.surface)
                        .stroke(Theme.ink, lineWidth: 2)
                        .frame(width: 14, height: 14)
                }
                .annotationTitles(.hidden)
            }
            Annotation(origin.name, coordinate: origin.location.coordinate) {
                Circle().fill(.blue).stroke(.white, lineWidth: 2).frame(width: 14, height: 14)
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        // 進み具合はカードで読み上げるので、地図の点は読み上げの対象から外す。
        .accessibilityHidden(true)
        .safeAreaInset(edge: .top, spacing: 0) { header().padding(12) }
        .safeAreaInset(edge: .bottom) { card.padding(.horizontal, 32).padding(.bottom, 8) }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(progress.map { "\($0.item)のある店を探しています" } ?? "近くの店を探しています")
                .font(Theme.jp(17, .bold))
            Text(progress.map { "近くの\($0.reading)件の公式ページを確認中" } ?? "場所と徒歩経路を調べています")
                .font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
            if let progress {
                ProgressView(value: Double(progress.finished.count), total: Double(progress.reading))
                    .tint(Theme.ink)
            } else {
                ProgressView()
            }
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface, in: .rect(cornerRadius: 20))
        .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        .accessibilityElement(children: .combine)
    }

    private var region: MKCoordinateRegion {
        let span = WalkLimit.spanDegrees(radiusMeters: radiusMeters)
        return MKCoordinateRegion(
            center: origin.location.coordinate,
            span: MKCoordinateSpan(latitudeDelta: span, longitudeDelta: span)
        )
    }
}
