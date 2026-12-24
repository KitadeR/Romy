import MapKit
import SwiftUI

/// 質問と、探している間の画面。同じ地図を動かさずに使い、選んだ範囲がそのまま検索に進むと分かるようにする。
struct SceneRangeScreen<Card: View>: View {
    /// 地図の中心。分からないときは地図を出さない。
    let center: ProposalPlace?
    /// いちばん広い範囲。選び直しても縮尺が変わらないよう、地図はこの円が収まる広さに固定する。
    let widestMeters: Double
    /// 実線の円。出発する場所が決まっていないときはnil。
    let selectedMeters: Double?
    var others: [WalkRange] = []
    var dots: [SearchDot] = []
    @ViewBuilder let card: () -> Card

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var position: MapCameraPosition = .automatic
    @State private var scale: MapScale?
    @State private var cardHeight: CGFloat = 0
    @State private var isShort = false

    private struct MapScale: Equatable {
        let center: CGPoint
        let pointsPerMeter: CGFloat
    }

    private static var space: NamedCoordinateSpace { .named("sceneRangeMap") }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize || isShort {
                // 文字が大きいとカードだけで画面が埋まるので、地図を小さくして全体を送れるようにする。
                ScrollView {
                    VStack(spacing: 0) {
                        map(covered: 0).frame(height: 260)
                        card()
                    }
                }
            } else {
                ZStack(alignment: .bottom) {
                    GeometryReader { geometry in
                        // 地図は画面の下端まで広げるので、カードの下の余白も足す。足りないと地図の権利表示が隠れる。
                        map(covered: cardHeight + geometry.safeAreaInsets.bottom).ignoresSafeArea()
                    }
                    // 文字を入れている間も、地図の位置と縮尺を変えない。
                    .ignoresSafeArea(.keyboard)
                    card()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
                            // 探し始めるとカードが低くなる。そこで地図まで動かないよう、広いほうに合わせておく。
                            cardHeight = max(cardHeight, height)
                        }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Theme.base
                .ignoresSafeArea()
                .onGeometryChange(for: Bool.self) { $0.size.height < 520 } action: { isShort = $0 }
                .ignoresSafeArea(.keyboard)
        }
    }

    @ViewBuilder private func map(covered: CGFloat) -> some View {
        if let center {
            MapReader { proxy in
                Map(position: $position, interactionModes: []) {
                    ForEach(Array(dots.enumerated()), id: \.element.id) { index, dot in
                        Annotation(dot.place.name, coordinate: dot.place.location.coordinate) {
                            SearchDotView(isChecked: dot.isChecked, order: index)
                        }
                        .annotationTitles(.hidden)
                    }
                }
                .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
                .safeAreaPadding(.bottom, covered)
                .onMapCameraChange(frequency: .continuous) { _ in measure(proxy, center: center) }
            }
            .overlay {
                if let scale, let selectedMeters {
                    WalkRangeRings(
                        center: scale.center, pointsPerMeter: scale.pointsPerMeter,
                        selectedMeters: selectedMeters, others: others
                    )
                }
            }
            .coordinateSpace(Self.space)
            // 範囲と進み具合はカードで読み上げるので、地図は読み上げの対象から外す。
            .accessibilityHidden(true)
            .onChange(of: region(around: center), initial: true) { _, region in
                position = .region(MKCoordinateRegion(
                    center: center.location.coordinate, latitudinalMeters: region.meters, longitudinalMeters: region.meters
                ))
            }
        } else {
            Color.clear
        }
    }

    private struct RegionKey: Equatable {
        let latitude: Double
        let longitude: Double
        let meters: Double
    }

    /// いちばん広い円の外に、少し余白を残す。
    private func region(around center: ProposalPlace) -> RegionKey {
        RegionKey(latitude: center.latitude, longitude: center.longitude, meters: max(widestMeters, 240) * 2 * 1.17)
    }

    /// 地図の縮尺は地図自身に聞く。画面の幅から計算すると、余白の分だけ円がずれる。
    private func measure(_ proxy: MapProxy, center: ProposalPlace) {
        let span = 1_000.0
        let coordinate = center.location.coordinate
        let north = CLLocationCoordinate2D(
            latitude: coordinate.latitude + span / 111_000, longitude: coordinate.longitude
        )
        guard let middle = proxy.convert(coordinate, to: Self.space),
              let top = proxy.convert(north, to: Self.space), middle.y > top.y else { return }
        let measured = MapScale(center: middle, pointsPerMeter: (middle.y - top.y) / span)
        if measured != scale { scale = measured }
    }
}
