import SwiftUI

/// 地図の上に重ねる円。選んだ範囲は実線、ほかの選択肢は点線で出し、広さを見比べられるようにする。
struct WalkRangeRings: View {
    let center: CGPoint
    let pointsPerMeter: CGFloat
    let selectedMeters: Double
    let others: [WalkRange]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var radius: CGFloat = 0

    private var target: CGFloat { selectedMeters * pointsPerMeter }

    var body: some View {
        ZStack {
            WalkRangeHole(center: center, radius: radius)
                .fill(Theme.surface.opacity(0.6), style: FillStyle(eoFill: true))
            ForEach(others) { range in
                let ring = range.meters * pointsPerMeter
                Circle()
                    .stroke(Theme.ink.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 5]))
                    .frame(width: ring * 2, height: ring * 2)
                    .position(center)
                Text("\(range.minutes)分")
                    .font(Theme.jp(12, .bold))
                    .foregroundStyle(Theme.actionSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Theme.surface, in: .capsule)
                    .position(x: center.x, y: center.y - ring)
            }
            Circle()
                .stroke(Theme.ink, lineWidth: 2.5)
                .frame(width: radius * 2, height: radius * 2)
                .position(center)
            Circle()
                .fill(.blue)
                .stroke(.white, lineWidth: 3)
                .frame(width: 15, height: 15)
                .position(center)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onChange(of: target, initial: true) { _, value in
            // 開いたときは青い点から広がり、選び直すと今の大きさから動く。
            withAnimation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.15)) { radius = value }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
