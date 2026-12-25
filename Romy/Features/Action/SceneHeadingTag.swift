import SwiftUI

/// 次に向かう場所の方向と、歩く時間。地図を店の周りに寄せて、行き先が画面の外に出ても向きが分かるようにする。
struct SceneHeadingTag: View {
    let heading: SceneHeading
    /// 地図の上になっている方角。地図を回しても、矢印は実際の向きを指す。
    let mapHeading: Double

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: "arrow.up")
                .font(.system(size: 11, weight: .bold))
                .rotationEffect(.degrees(heading.degrees - mapHeading))
                .accessibilityHidden(true)
            Text("\(heading.title)へ 徒歩\(heading.walkMinutes)分")
                .font(Theme.jp(12, .medium))
                .lineLimit(1)
        }
        .foregroundStyle(Theme.ink)
        .padding(.horizontal, 11)
        .padding(.vertical, 6)
        .background {
            Capsule().fill(Theme.surface).shadow(color: .black.opacity(0.12), radius: 4, y: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
