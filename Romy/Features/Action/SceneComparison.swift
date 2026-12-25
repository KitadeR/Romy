import MapKit
import SwiftUI

/// 地図の下に、比べる案をすべて並べる。お知らせは、伝えることがある間だけ一覧の上に出す。
struct SceneComparison<Header: View, Notice: View>: View {
    let model: ActionSceneModel
    let input: SceneInput
    @Binding var position: MapCameraPosition
    let open: (String) -> Void
    let refine: (ActionSceneModel.Refinement) -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let notice: () -> Notice
    /// The height the card and notices cover, kept clear when the map frames the ways.
    @State private var overlayHeight: CGFloat = 0
    @State private var mapHeading: Double = 0
    @State private var selectionFeedback = 0
    @Environment(\.dynamicTypeSize) private var typeSize

    private var currentID: String { model.selectedID ?? model.ways.first?.id ?? "" }

    var body: some View {
        GeometryReader { geometry in
            if typeSize.isAccessibilitySize || geometry.size.height < 520 {
                ScrollView {
                    VStack(spacing: 0) {
                        header().padding(12)
                        map.frame(height: 240)
                        VStack(spacing: 10) {
                            headingTag
                            notice().padding(.horizontal, 16)
                            // 画面ごと縦に送れるので、一覧の中では送らない。
                            card(maxListHeight: .infinity)
                        }
                        .padding(.top, 12)
                    }
                }
            } else {
                ZStack(alignment: .bottom) {
                    map
                        .safeAreaPadding(.bottom, overlayHeight)
                        .safeAreaInset(edge: .top, spacing: 0) { header().padding(12) }
                        .ignoresSafeArea(.container, edges: .bottom)
                    VStack(spacing: 10) {
                        headingTag
                        notice().padding(.horizontal, 16)
                        card(maxListHeight: geometry.size.height * 0.45)
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { overlayHeight = $0 }
                }
            }
        }
        .background(Theme.base)
        .sensoryFeedback(.selection, trigger: selectionFeedback)
    }

    private var map: some View {
        SceneMap(input: input, options: model.ways, selectedID: currentID, routes: model.routes,
                 position: $position, mapHeading: $mapHeading, onSelect: select)
    }

    private func card(maxListHeight: CGFloat) -> some View {
        SceneComparisonCard(model: model, input: input, selectedID: currentID, maxListHeight: maxListHeight,
                            onSelect: select, onOpen: { id in
            select(id)
            open(id)
        }, onRefine: refine)
    }

    @ViewBuilder private var headingTag: some View {
        if let heading = model.ways.first(where: { $0.id == currentID })?.way.heading {
            SceneHeadingTag(heading: heading, mapHeading: mapHeading)
        }
    }

    private func select(_ id: String) {
        if id != currentID { selectionFeedback += 1 }
        model.selectedID = id
    }
}
