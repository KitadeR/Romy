import SwiftUI

/// 選んだ範囲の外側だけを塗る形。偶奇の規則で塗ると、円の中が抜ける。
struct WalkRangeHole: Shape {
    let center: CGPoint
    var radius: CGFloat

    var animatableData: CGFloat {
        get { radius }
        set { radius = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path(rect)
        path.addEllipse(in: CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2
        ))
        return path
    }
}
