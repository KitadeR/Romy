import SwiftUI

/// 休む店・食べる店のカード。写真・店名と、その店について確かめたことを1つにまとめる。
struct SceneSeatCard: View {
    let step: SceneStep
    /// 地図のピンと同じ文字。
    let letter: String?
    let pictureHeight: CGFloat
    let wish: WishMark?
    let wishSource: URL?
    let hours: SceneHours?
    let isCheckingHours: Bool
    let hoursAllowed: Bool
    let onAllowHours: () -> Void
    @State private var picture = LookAroundPictureModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LookAroundPicture(place: step.place, kind: step.kind, height: pictureHeight, picture: picture)
                .id(step.place.scenePlaceKey)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if let letter { SceneLetter(id: letter) }
                    Text(step.place.name).font(Theme.jp(17, .bold))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let wish { SceneEvidenceRow(wish: wish, explains: true, hasBand: false) }
                SceneHoursRow(step: step, fact: hours, isChecking: isCheckingHours, isAllowed: hoursAllowed)
                SceneEvidenceRow(symbol: "questionmark.circle", title: "席の空きは未確認")
                if !hoursAllowed {
                    Button("営業時間を調べる", action: onAllowHours)
                        .buttonStyle(.glass).font(Theme.jp(13, .medium)).frame(minHeight: 44)
                }
                SceneSourceButtons(place: step.place, wishSource: wishSource, hoursSource: hours?.sourcePage)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
        }
        .padding(8)
        .padding(.bottom, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(DayLineCard())
    }
}
