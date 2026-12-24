import SwiftUI

/// 見つけた店の点。検索の結果は一度に届くので、近い店から順に出して、広がって探している様子にする。
struct SearchDotView: View {
    let isChecked: Bool
    let order: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var isFilled = false

    private var delay: Double { Double(order) * 0.06 }

    var body: some View {
        Circle()
            .fill(isFilled ? Theme.ink : Theme.surface)
            .stroke(Theme.ink, lineWidth: 2)
            .frame(width: 14, height: 14)
            .scaleEffect(isShown ? 1 : 0.01)
            .opacity(isShown ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.4).delay(delay)) { isShown = true }
            }
            .onChange(of: isChecked, initial: true) { _, checked in
                // 出てすぐ黒くなると調べた様子が見えないので、出そろうころに変える。
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.2).delay(delay + 0.4)) { isFilled = checked }
            }
    }
}
