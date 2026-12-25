import SwiftUI

/// Action Home 「観光の時間」 (Figma 71:288, 26-01; Notion 02 §6-4 2026-10-27): shown instead of Plan Home on the days
/// of the trip. The cover behind the sheet carries the day and, big, where the person is; the sheet carries today
/// as the itinerary's line (`ActionDayLine`) and tonight's stay. Nothing about the Shinkansen (保留, 2026-10-16).
struct ActionHomeCover: View {
    let trip: Trip
    let actions: HomeActions
    @Environment(LocationProvider.self) private var location
    @State private var here: String?

    private let text = DateText(calendar: .current, holidays: .bundled)
    private static let sky = [Color(hex: 0x7DB2E6), Color(hex: 0xC9B3C9), Color(hex: 0xEFB48E)]
    private var photo: UIImage? { trip.photo.flatMap(UIImage.init(data:)) }

    private var day: Int? {
        trip.dates.dayNumber(on: RomyClock.now, calendar: text.calendar)
    }

    /// The ward is asked again only after moving about 500 m, not on every location update.
    private var lookUpKey: String? {
        location.location.map { "\(Int($0.coordinate.latitude * 200)),\(Int($0.coordinate.longitude * 200))" }
    }

    /// Where the person is; without it, where the plan that is 今 is, then the trip's destination
    /// (Notion 02 §6-4, 2026-10-08 案: 位置情報を許可しない人には旅程のその日の行き先).
    private var bigName: String {
        if let here {
            return ActionToday.shortArea(here)
        }
        let today = day.map { trip.items(on: $0) } ?? []
        if let area = today.first(where: { $0.doneAt == nil })?.area {
            return ActionToday.shortArea(area)
        }
        return trip.destinations.first?.name ?? trip.name
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
                .frame(height: 420)
                .overlay {
                    if let photo {
                        Image(uiImage: photo).resizable().scaledToFill()
                            .overlay(LinearGradient(
                                colors: [.black.opacity(0.2), .clear, .black.opacity(0.15)],
                                startPoint: .top, endPoint: .bottom
                            ))
                    } else {
                        LinearGradient(colors: Self.sky, startPoint: .top, endPoint: .bottom)
                    }
                }
                .clipped()
                .frame(maxHeight: .infinity, alignment: .top)
                .ignoresSafeArea(edges: .top)
            VStack(alignment: .leading, spacing: 4) {
                if let day {
                    Text(ItineraryDays(dates: trip.dates, text: text).caption(for: .day(day), hasDestination: true))
                        .font(Theme.jp(14, .medium))
                }
                PlanHomeTripName(name: trip.name, size: 18, action: actions.showTrips)
                Text(bigName)
                    .font(Theme.jp(56, .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.top, 26)
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.15), radius: 6)
            .padding(.horizontal, 24)
            .padding(.top, 24)
        }
        .task { location.start() }
        .task(id: lookUpKey) {
            guard let coordinate = location.location?.coordinate else { return }
            here = await PlaceSearch.lookUpWard(latitude: coordinate.latitude, longitude: coordinate.longitude)
        }
    }
}

/// What slides over the Action cover.
struct ActionHomeSheet: View {
    let trip: Trip
    let actions: HomeActions
    let travel: TravelTimes
    let onToggleDone: (ItineraryItem) -> Void
    let onAddPlans: () -> Void
    /// Puts a confirmed way into the itinerary (段階6); nil once it is in.
    let onApplyScene: (SceneApply) -> SceneApply.Problem?
    /// After the proposal has closed: show the itinerary with the new plans.
    let onSceneApplied: () -> Void

    @State private var proposing: SceneRequest?
    @State private var applied = false

    private let text = DateText(calendar: .current, holidays: .bundled)

    private var today: ActionToday? {
        guard let day = trip.dates.dayNumber(on: RomyClock.now, calendar: text.calendar) else { return nil }
        let plans = trip.items(on: day)
        let schedule = trip.schedule(
            of: plans, on: RomyClock.now, calendar: text.calendar, travelMinutes: { travel.minutes(from: $0, to: $1) }
        )
        return ActionToday(plans: plans, day: day, schedule: schedule, stay: trip.stayTonight(on: day))
    }

    var body: some View {
        // 「あと40分」と今の丸は時刻で変わるので、旅程と同じ間隔で描き直す。
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: RomyClock.timelineDate(context.date))
        }
        .task(id: trip.items.count) { await loadTravel() }
        .sheet(item: $proposing, onDismiss: showApplied) { request in
            ActionSceneSheet(request: request, facts: .live(trip: trip)) { change in
                let problem = onApplyScene(change)
                if problem == nil {
                    applied = true
                    proposing = nil
                }
                return problem
            }
            .presentationDetents([.large])
        }
    }

    private func content(now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if actions.isExpanded {
                    PlanHomeTripName(name: trip.name, size: 22, action: actions.showTrips)
                        .foregroundStyle(Theme.ink)
                        .padding(.top, 8)
                }
                if let today {
                    ActionDayLine(
                        today: today,
                        nowMinutes: Trip.minutes(of: now, on: now, calendar: text.calendar) ?? 0,
                        travelMinutes: travelMinutes,
                        onOpen: { actions.openPlan($0.id) },
                        onToggleDone: onToggleDone,
                        onAsk: { ask($0, today: today) },
                        onAddPlans: onAddPlans
                    )
                    if let stay = tonightOnly(today) {
                        stayRow(stay)
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 30)
            .padding(.bottom, 140)
        }
        .scrollIndicators(.hidden)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.surface.ignoresSafeArea())
    }

    private func ask(_ state: ActionState, today: ActionToday) {
        let minutes = Trip.minutes(of: RomyClock.now, on: RomyClock.now, calendar: text.calendar) ?? 0
        proposing = SceneRequest(
            today: today, plans: trip.items(on: today.day).map { $0.snapshot() }, state: state,
            nowMinutes: minutes, travelMinutes: today.now.map(travelMinutes) ?? 0
        )
    }

    private func showApplied() {
        guard applied else { return }
        applied = false
        onSceneApplied()
    }

    /// The day's travel times, so the times here match the itinerary's.
    private func loadTravel() async {
        guard let day = today?.day else { return }
        let plans = trip.items(on: day)
        await travel.load(zip(plans, plans.dropFirst()).compactMap { TravelTimes.move(from: $0, to: $1) })
    }

    /// 旅程と同じ時刻で空きを出すため、同じ移動時間を使う。まだ分からない間は0として数える。
    private func travelMinutes(to row: ActionToday.Row) -> Int {
        guard let day = today?.day else { return 0 }
        let plans = trip.items(on: day)
        guard let index = plans.firstIndex(where: { $0.id == row.item.id }), index > 0 else { return 0 }
        return travel.minutes(from: plans[index - 1], to: row.item)
    }

    // MARK: - 今夜の宿

    /// 連泊の途中や、チェックインを済みにしたあとは、線の上に宿が出ない。帰る場所が分かるよう別に出す。
    private func tonightOnly(_ today: ActionToday) -> ItineraryItem? {
        guard let stay = today.stay else { return nil }
        let isOnLine = today.now?.item.id == stay.id || today.remaining.contains { $0.item.id == stay.id }
        return isOnLine ? nil : stay
    }

    private func stayRow(_ stay: ItineraryItem) -> some View {
        Button { actions.openPlan(stay.id) } label: {
            HStack(spacing: 8) {
                Image(systemName: "bed.double")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.actionSecondary)
                    .accessibilityHidden(true)
                Text(stay.title).font(Theme.jp(14, .bold)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer(minLength: 8)
                Text("今夜の宿").font(Theme.jp(12, .medium)).foregroundStyle(Theme.actionSecondary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(Theme.fill))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.leading, TimeLineLayout.timeWidth + TimeLineLayout.rowSpacing)
    }
}
