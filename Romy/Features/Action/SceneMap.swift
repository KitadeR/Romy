import MapKit
import SwiftUI

struct SceneMap: View {
    let input: SceneInput
    let options: [SceneOption]
    let selectedID: String
    let routes: SceneRoutes
    @Binding var position: MapCameraPosition
    /// 地図の上になっている方角。行き先の矢印を、地図の向きに合わせるために返す。
    @Binding var mapHeading: Double
    let onSelect: (String) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // 地図は南のピンを上に重ねる。選んでいる案を隠さないよう、地図にも選択中と伝えて前に出す。
        Map(position: $position, selection: .constant(selectedPinKey)) {
            if let option = options.first(where: { $0.id == selectedID }) {
                // 選ぶのは店なので、店までの道を濃く、そのあとの行き先までの道を薄くする。
                lines(legs(from: option.way.stopsToCompare.last?.place, along: option.way.steps
                    .dropFirst(option.way.stopsToCompare.count).map(\.place)), color: Theme.secondary)
                lines(legs(from: input.origin, along: option.way.stopsToCompare.map(\.place)), color: Theme.ink)
                ForEach(landmarks(of: option), id: \.place.scenePlaceKey) { step in
                    if step.kind == .lockerDrop {
                        Annotation(step.title, coordinate: step.place.location.coordinate) {
                            Image(systemName: "lock.fill").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Theme.surface).frame(width: 28, height: 28)
                                .background(Theme.ink, in: .circle)
                                .accessibilityLabel(step.title)
                        }
                        .annotationTitles(.hidden)
                    } else {
                        Marker(step.title, systemImage: step.kind == .next ? "flag.fill" : "bag.fill",
                               coordinate: step.place.location.coordinate).tint(.secondary)
                    }
                }
            }
            ForEach(pins, id: \.place.scenePlaceKey) { pin in
                Annotation(pin.place.name, coordinate: pin.place.location.coordinate, anchor: .bottom) {
                    if let first = pin.ids.first, pin.ids.count == 1 {
                        Button { onSelect(first) } label: { pinLabel(pin) }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(pin.place.name)、\(first)の案")
                    } else {
                        Menu {
                            ForEach(pin.ids, id: \.self) { id in
                                Button("\(id)の案") { onSelect(id) }
                            }
                        } label: { pinLabel(pin) }
                        .accessibilityLabel("\(pin.place.name)を通る案")
                    }
                }
                .annotationTitles(.hidden)
                .tag(pin.place.scenePlaceKey)
            }
            Annotation(input.origin.name, coordinate: input.origin.location.coordinate) {
                Circle().fill(.blue).frame(width: 12, height: 12)
                    .overlay(Circle().stroke(.white, lineWidth: 2)).accessibilityLabel(input.origin.name)
            }
            .annotationTitles(.hidden)
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .mapControls { MapScaleView() }
        .onAppear {
            // 比較中は同じ縮尺を保つ。戻ってきたときも手動で動かした地図を引き継ぐ。
            if position == .automatic { position = overview }
        }
        .onChange(of: comparedKeys) {
            // 候補が入れ替わると、寄せた地図の外に新しい店が出ることがある。
            withAnimation(reduceMotion ? nil : .smooth) { position = overview }
        }
        .onMapCameraChange { mapHeading = $0.camera.heading }
    }

    @MapContentBuilder private func lines(_ keys: [SceneRouteKey], color: Color) -> some MapContent {
        ForEach(keys, id: \.self) { key in
            if let route = routes.routes[key] {
                MapPolyline(route.polyline)
                    .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private struct Pin {
        let place: ProposalPlace
        var ids: [String]
    }

    private var pins: [Pin] {
        var pins: [Pin] = []
        for option in options {
            guard let place = option.way.seatPlace ?? option.way.steps.first?.place else { continue }
            if let index = pins.firstIndex(where: { $0.place.latitude == place.latitude
                && $0.place.longitude == place.longitude }) {
                pins[index].ids.append(option.id)
            } else {
                pins.append(Pin(place: place, ids: [option.id]))
            }
        }
        return pins
    }

    private var selectedPinKey: String? {
        pins.first { $0.ids.contains(selectedID) }?.place.scenePlaceKey
    }

    private func pinLabel(_ pin: Pin) -> some View {
        let active = pin.ids.contains(selectedID)
        return Text(pin.ids.joined(separator: "·"))
            .font(Theme.latin(13, .bold)).padding(.horizontal, 10).frame(minWidth: 30, minHeight: 30)
            .foregroundStyle(active ? Theme.surface : Theme.ink)
            .background(active ? Theme.ink : Theme.surface, in: .capsule)
            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            .frame(minWidth: 44, minHeight: 44)
    }

    private func legs(from start: ProposalPlace?, along places: [ProposalPlace]) -> [SceneRouteKey] {
        let points = [start].compactMap(\.self) + places
        var seen: Set<SceneRouteKey> = []
        return zip(points, points.dropFirst()).map { SceneRouteKey($0, $1) }.filter { seen.insert($0).inserted }
    }

    private var comparedKeys: [String] {
        options.flatMap { $0.way.stopsToCompare.map(\.place.scenePlaceKey) }
    }

    private func landmarks(of option: SceneOption) -> [SceneStep] {
        var seen = Set(pins.map { $0.place.scenePlaceKey })
        return option.way.steps.filter { seen.insert($0.place.scenePlaceKey).inserted }
    }

    private var overview: MapCameraPosition {
        let places = [input.origin] + options.flatMap { $0.way.stopsToCompare.map(\.place) }
        var bounds = MKMapRect.null
        for place in places {
            let point = MKMapPoint(place.location.coordinate)
            bounds = bounds.union(MKMapRect(x: point.x, y: point.y, width: 1, height: 1))
        }
        for key in options.flatMap({ legs(from: input.origin, along: $0.way.stopsToCompare.map(\.place)) }) {
            if let route = routes.routes[key] { bounds = bounds.union(route.polyline.boundingMapRect) }
        }
        let padding = 100 * MKMapPointsPerMeterAtLatitude(input.origin.latitude)
        return .rect(bounds.insetBy(dx: -max(padding, bounds.width * 0.2),
                                    dy: -max(padding, bounds.height * 0.25)))
    }
}
