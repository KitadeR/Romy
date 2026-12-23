import MapKit
import SwiftUI

extension SceneStep.Kind {
    var emoji: String {
        switch self {
        case .dropLuggage: "🧳"
        case .rest: "☕"
        case .eat: "🍙"
        case .checkIn: "🏨"
        case .lockerDrop, .lockerPickUp: "🔒"
        case .next: "📍"
        }
    }
}

extension SceneWay {
    /// The place the way adds to sit in (a rest or a meal), whose picture leads the card.
    var seatPlace: ProposalPlace? {
        steps.first { $0.kind == .rest || $0.kind == .eat }?.place
    }

    /// Whether that place is a rest or a meal, for the symbol shown where it has no picture.
    var seatKind: SceneStep.Kind {
        steps.first { $0.kind == .rest || $0.kind == .eat }?.kind ?? .rest
    }

    /// 店名の下の1行。店の種類・歩く時間・休める時間だけを見せ、手順は詳細で示す。
    var metricsText: String {
        if let meal = steps.first(where: { $0.kind == .eat }) {
            // 宿で休む時間は食事に含めず、店で過ごす時間だけを見せる。
            let stay = DurationText.text(minutes: meal.leaveMinutes - meal.startMinutes)
            return "食事  ·  徒歩\(walkMinutes)分  ·  滞在 約\(stay)"
        }
        let kind = seatPlace == nil ? "宿" : "カフェ"
        return "\(kind)  ·  徒歩\(walkMinutes)分  ·  休憩 約\(DurationText.text(minutes: sitMinutes))"
    }

    /// 荷物を手放せるかが確かでないとき、何が分からないか。
    var luggageUnknownCaption: String? {
        if steps.contains(where: { $0.kind == .lockerDrop }) { return "ロッカーの空きは未確認" }
        if steps.contains(where: { $0.kind == .dropLuggage && $0.isUnknown }) { return "宿で預けられるかは未確認" }
        return nil
    }

    /// 荷物を先に手放す案の、預ける場所。
    var luggageDrop: SceneStep? { steps.first { $0.kind == .lockerDrop || $0.kind == .dropLuggage } }
}

/// 案の記号。地図のピンと同じ文字で、どの案かを結び付ける。
struct SceneLetter: View {
    let id: String

    var body: some View {
        Text(id).font(Theme.latin(12, .bold)).foregroundStyle(Theme.surface)
            .padding(5).frame(minWidth: 22, minHeight: 22)
            .background(Theme.ink, in: .circle)
            .accessibilityLabel("\(id)案")
    }
}

/// One way, floating over the comparison map (Figma MMcgDOW44iAxjwHqqJe4nj 20:257). The picture frame keeps one
/// height in every state, and until the picture is settled the whole card shows as loading.
struct SceneWayCard: View {
    let option: SceneOption
    var wish: WishMark?
    /// 「候補2件中1件目」, read out in place of the hidden page counter.
    var position = ""
    let open: () -> Void
    @State private var picture = LookAroundPictureModel()

    private var isLoading: Bool {
        guard let place = option.way.seatPlace, case .loading = picture.phase(for: place) else { return false }
        return true
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 12) {
                Group {
                    if let place = option.way.seatPlace {
                        LookAroundPicture(place: place, kind: option.way.seatKind, height: 128, picture: picture)
                            .id(place.scenePlaceKey)
                    } else {
                        NoPicture(kind: option.way.steps.first?.kind ?? .next, text: "写真はありません", height: 128)
                    }
                }
                .accessibilityHidden(true)
                .padding([.top, .horizontal], 8)
                details
                    .redacted(reason: isLoading ? .placeholder : [])
                    .modifier(LoadingShimmer(isLoading: isLoading))
                    .padding(.horizontal, 16).padding(.bottom, 16)
            }
            // Side by side the cards take the tallest one's height, so a long name never moves the others.
            .frame(maxHeight: .infinity, alignment: .top)
            .foregroundStyle(Theme.ink)
            .background(Theme.surface, in: .rect(cornerRadius: 20))
            .contentShape(.rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.12), radius: 10, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue([position, isLoading ? "写真を読み込み中" : ""].filter { !$0.isEmpty }.joined(separator: "、"))
        .accessibilityHint("この案の詳細を表示")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SceneLetter(id: option.id)
                Text(option.way.seatPlace?.name ?? option.way.steps.first?.title ?? option.way.reason.headline)
                    .font(Theme.jp(20, .bold))
                Spacer(minLength: 4)
                Image(systemName: "chevron.right").font(.caption.bold()).accessibilityHidden(true)
            }
            Text(option.way.metricsText).font(Theme.jp(15, .bold)).monospacedDigit()
            if !option.way.fits {
                Text("\(option.way.shortfallMinutes)分足りません").font(Theme.jp(14, .bold))
            }
            if let drop = option.way.luggageDrop {
                SceneEvidenceRow(symbol: drop.kind == .lockerDrop ? "lock" : "suitcase.rolling",
                                 title: option.way.reason.headline, detail: luggageDetail(drop), isConfirmed: true)
            }
            if let wish { SceneEvidenceRow(wish: wish) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func luggageDetail(_ drop: SceneStep) -> String {
        if drop.kind == .lockerDrop { return "\(drop.place.name) · 空きは未確認" }
        return "\(drop.title) · \(option.luggageCaption ?? (drop.isUnknown ? "預けられるかは未確認" : "預けられます"))"
    }
}

/// The shared shimmer, only while something is loading.
private struct LoadingShimmer: ViewModifier {
    let isLoading: Bool

    func body(content: Content) -> some View {
        if isLoading { content.modifier(Shimmer()) } else { content }
    }
}

/// 詳細の先頭。カードと同じ店名・時間を、写真と一緒に見せる。
struct SceneWaySummary: View {
    let option: SceneOption
    @State private var picture = LookAroundPictureModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                SceneLetter(id: option.id)
                Text(option.way.seatPlace?.name ?? option.way.steps.first?.title ?? option.way.reason.headline)
                    .font(Theme.jp(20, .bold))
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Text(option.way.metricsText).font(Theme.jp(15, .bold)).monospacedDigit()
            // Spare minutes only mean something when the way walks to a fixed plan at the end.
            if !option.way.fits {
                Text("\(option.way.shortfallMinutes)分足りません").font(Theme.jp(14, .bold))
            } else if option.way.endsAtPlan {
                Text("次の予定まで余裕\(option.way.slackMinutes)分")
                    .font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
            }
            if option.way.luggageDrop != nil {
                Text(option.way.reason.headline).font(Theme.jp(13, .medium)).foregroundStyle(Theme.actionSecondary)
            }
            if let seat = option.way.seatPlace {
                // 荷物の案は手順が多いので、写真を低くして手順を早く見せる。
                LookAroundPicture(place: seat, kind: option.way.seatKind,
                                  height: option.way.luggageDrop == nil ? 140 : 96, picture: picture)
                    .id(seat.scenePlaceKey)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The real times and names behind the summary. It changes nothing; the itinerary changes only from `ScenePreview`.
struct SceneStepList: View {
    let option: SceneOption
    let input: SceneInput
    let onReplace: (Int) -> Void

    /// 差し替えられる立ち寄り先。
    private var seatIndex: Int? { option.way.steps.firstIndex { $0.kind == .rest || $0.kind == .eat } }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack { heading; Spacer(); replaceButton }
                VStack(alignment: .leading, spacing: 8) { heading; replaceButton }
            }
            ForEach(Array(option.way.steps.enumerated()), id: \.offset) { _, step in
                VStack(alignment: .leading, spacing: 6) {
                    if step.walkBeforeMinutes > 0 {
                        Text("徒歩 \(step.walkBeforeMinutes)分").font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                    }
                    HStack(alignment: .top, spacing: 12) {
                        Text(DaySchedule.clock(step.kind == .next ? input.endMinutes : step.startMinutes))
                            .font(Theme.latin(13, .bold)).frame(minWidth: 48, alignment: .leading)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(step.kind.emoji) \(stepTitle(step))\(step.isUnknown ? " ？" : "")")
                                .font(Theme.jp(15, .medium))
                            if let note = note(step) {
                                Text(note).font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(Theme.ink)
    }

    private var heading: some View {
        Text("手順と時刻").font(Theme.jp(15, .bold)).accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var replaceButton: some View {
        if let seatIndex {
            Button(option.way.seatKind == .eat ? "別の食事先を探す" : "別のカフェを探す") {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                onReplace(seatIndex)
            }
            .font(Theme.jp(14, .medium)).buttonStyle(.glass).tint(Theme.ink)
            .frame(minHeight: 44)
            .disabled(option.isUnavailable)
        }
    }

    /// 同じロッカーが2回並ぶので、預けるのか受け取るのかを書く。
    private func stepTitle(_ step: SceneStep) -> String {
        step.kind == .lockerDrop || step.kind == .lockerPickUp ? step.planTitle : step.title
    }

    private func note(_ step: SceneStep) -> String? {
        if step.kind == .next {
            return "予約・固定の時刻は動かしません（\(DaySchedule.clock(step.arriveMinutes))到着の目安）"
        }
        guard step.kind == .checkIn, let opens = input.stay?.checkInMinutes else { return nil }
        return "\(DaySchedule.clock(opens))から ・ 部屋で約"
            + DurationText.text(minutes: step.leaveMinutes - step.startMinutes)
    }
}

/// The check under a summary (Figma 23 2版 04): the line, the source tag that opens the page, the date it was
/// checked, the conditions the source writes, and what was not checked.
struct LuggageFactDetail: View {
    let fact: LuggageFact
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(fact.caption).font(Theme.jp(13, .medium))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let source = fact.sources.first, let url = URL(string: source.url) {
                    Button { openURL(url) } label: {
                        Text(source.official ? "公式" : "ほかの出典").font(Theme.jp(11, .medium))
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .foregroundStyle(source.official ? Theme.surface : Theme.ink)
                            .background(source.official ? Theme.ink : Theme.base, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(source.official ? "公式の出典を開く" : "ほかの出典を開く")
                }
                Text(fact.checkedDateText()).font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
            }
            if !fact.conditions.isEmpty {
                Text(fact.conditions.joined(separator: " ・ ")).font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if fact.result == .official || fact.result == .introduced || fact.hasLocker {
                Text("当日に受け付けてもらえるかは確かめていません").font(Theme.jp(12)).foregroundStyle(Theme.actionSecondary)
            }
            Text("AIが調べた情報です。変わっていることがあります。").font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
        }
        .foregroundStyle(Theme.ink)
    }
}
