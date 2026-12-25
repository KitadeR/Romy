import MapKit
import SwiftUI

/// 地図上で比較中の案と、詳細・確定画面への遷移を独立して管理する。
struct ActionSceneSheet: View {
    @State private var model: ActionSceneModel
    @Environment(LocationProvider.self) private var location
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 今聞いていること。答えて探し始めるとnilになる。
    @State private var question: SceneQuestion?
    @State private var strength: TiredStrength = .quite
    /// 「休む」に足した条件（荷物も預ける・何か食べる）。
    @State private var extras: Set<ActionState> = []
    @State private var editedNote = ""
    /// 案を見たあとの編集中か。閉じるボタンで、シートごと閉じずに案へ戻す。
    @State private var isEditing = false
    /// 質問に答えて探した回数と、探している様子を見せ終えた回。
    @State private var searchCount = 0
    @State private var presentedSearch: Int?
    /// 案ができていれば、件数を伝えてよい頃合い。
    @State private var announcesFound = false
    @State private var chosenOrigin: ProposalPlace?
    @State private var choosingOrigin = false
    @State private var refinement: ActionSceneModel.Refinement?
    @State private var explainsHours = false
    @State private var promptedHours = false
    @AppStorage("romy.scene.hoursConsent") private var hoursConsent = false
    @State private var explainsWish = false
    @AppStorage(WishConsent.key) private var wishConsent = false
    @State private var fromPlan = false
    @State private var revision = 0
    @State private var path: [Page] = []
    @State private var position: MapCameraPosition = .automatic
    @State private var replacing: StopSelection?
    @State private var editingLength = false
    @State private var problem: SceneApply.Problem?
    /// Puts the confirmed way into the itinerary; returns why it could not, or nil once it is in.
    let onApply: (SceneApply) -> SceneApply.Problem?

    init(
        request: SceneRequest, facts: LuggageFacts = .off,
        onApply: @escaping (SceneApply) -> SceneApply.Problem?
    ) {
        _model = State(initialValue: ActionSceneModel(request: request, facts: facts))
        _question = State(initialValue: SceneQuestion.first(
            for: request.states, canReadNote: OnDeviceIntake.isAvailable
        ))
        _extras = State(initialValue: request.states.subtracting([.tired]))
        self.onApply = onApply
    }

    private var origin: ProposalPlace? {
        if let chosenOrigin { return chosenOrigin }
        if fromPlan {
            return model.request.currentPlace
        }
        return location.location.map {
            ProposalPlace(name: "現在地", latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude)
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.surface.ignoresSafeArea()
                if showsResults {
                    resultScreen.accessibilityHidden(showsRange)
                }
                if showsRange {
                    rangeScreen.zIndex(1)
                }
            }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Page.self) { page in destination(page) }
        }
        .background(Theme.surface)
        .presentationBackground(Theme.surface)
        .task { location.start() }
        .task(id: refreshKey) { await refresh() }
        .task(id: presentingID) { await presentSearch() }
        .sheet(isPresented: $choosingOrigin) {
            SceneOriginPicker { place in
                chosenOrigin = place; fromPlan = false; refinement = nil; revision += 1
            }
        }
        .alert("この店の営業時間を調べる", isPresented: $explainsHours) {
            Button("同意して調べる") { hoursConsent = true }
            Button("今はしない", role: .cancel) { }
        } message: {
            Text("店舗の名前・住所・対象日をRomyの中継サーバー経由でPerplexityの検索AIへ送ります。旅程全体や現在地は送りません。公式情報でも臨時変更や空席は保証できません。1回のRomy Nowで荷物預かりと合わせて3回まで確認します。")
        }
        .alert("\(model.wishItem ?? "品")があるか調べる", isPresented: $explainsWish) {
            Button("同意して調べる", action: allowWish)
            Button("今はしない", role: .cancel) { }
        } message: {
            Text("近くの店舗の名前・公式ページのURLと、探している品の名前「\(model.wishItem ?? "")」をRomyの中継サーバーへ送り、公式ページに記載があるかを読み取ります。一言の文・現在地・旅程は送りません。次からは探すときに自動で確認します。")
        }
    }

    private var showsRange: Bool {
        needsOrigin || question != nil || model.phase == .searching || isPresentingSearch
    }

    /// 案の地図は作り始めが白く見えるので、件数を伝えている間に、下で先に用意しておく。
    private var showsResults: Bool {
        !showsRange || (announcesFound && question == nil && !needsOrigin && model.phase == .ready)
    }

    @ViewBuilder private var resultScreen: some View {
        if let input = model.input, !model.ways.isEmpty {
            SceneComparison(model: model, input: input, position: $position) { id in
                path.append(.detail(id))
            } refine: { kind in
                refine(kind)
            } header: {
                controls
            } notice: {
                sceneNotices
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    controls
                    content
                    if model.noteFailed {
                        Text("一言を読み取れませんでした。内容を短くして、もう一度お試しください。")
                            .font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
                    }
                    if !model.preferences.unhandled.isEmpty {
                        Text("未反映：" + model.preferences.unhandled.joined(separator: "・"))
                            .font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
                    }
                    if model.input?.end == .chosen, model.preferences.totalMinutes == nil {
                        ChosenLengthSlider(minutes: $model.chosenMinutes) { revision += 1 }
                    }
                }.padding(16)
            }
        }
    }

    /// 案を出したあとでも同意でき、その場で探し直して確認できた店を先に並べる。
    private func allowWish() {
        wishConsent = true
        refinement = nil
        revision += 1
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 8) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 10) {
                    Button(action: startEditing) {
                        HStack {
                            ViewThatFits(in: .horizontal) {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    conditionTitle.lineLimit(1)
                                    conditionDetail.lineLimit(1)
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    conditionTitle
                                    conditionDetail
                                }
                            }
                            Spacer(minLength: 6)
                            Image(systemName: "pencil").accessibilityHidden(true)
                        }
                        .multilineTextAlignment(.leading).padding(.horizontal, 8).frame(minHeight: 34)
                    }
                    .buttonStyle(.glass).buttonBorderShape(.roundedRectangle(radius: 20)).controlSize(.regular)
                    .accessibilityHint("条件を編集")
                    SceneCloseButton { dismiss() }
                }
            }
            // どちらもないときに空の段を残すと、見出しの下に余白だけが空く。
            if showsLengthControl || !model.preferences.captions.isEmpty {
                HStack(spacing: 8) {
                    lengthControl
                    conditionChips
                }
            }
        }
    }

    private var conditionSummary: String {
        ActionState.allCases.filter(model.states.contains).map {
            $0 == .tired ? "\($0.label)・\(selectedRange.summary)" : $0.label
        }.joined(separator: "・")
    }

    private var conditionTitle: some View {
        Text(conditionSummary.isEmpty ? "候補を比べる" : conditionSummary).font(Theme.jp(16, .bold))
    }

    /// どこから、いつまでの案か。現在地から探しているときは、分かりきっているので場所を書かない。
    @ViewBuilder private var conditionDetail: some View {
        if let input = model.input {
            let start = input.origin.name == "現在地" ? nil : "\(input.origin.name)から"
            let texts = [start, untilText(input)].compactMap(\.self)
            if !texts.isEmpty {
                Text(texts.joined(separator: " ・ "))
                    .font(Theme.jp(13, .medium))
                    .foregroundStyle(Theme.actionSecondary)
                    .accessibilityLabel([start, caption(input)].compactMap(\.self).joined(separator: "、"))
            }
        }
    }

    /// What used to sit in a band under the cards, shown above them only while it applies.
    @ViewBuilder private var sceneNotices: some View {
        VStack(spacing: 6) {
            if model.isRefining {
                notice { HStack(spacing: 8) { ProgressView().controlSize(.mini); Text("候補を絞り直しています") } }
            }
            if let item = model.wishItem, !wishConsent {
                Button("\(item)があるか公式ページで調べる", systemImage: "text.magnifyingglass") { explainsWish = true }
                    .font(Theme.jp(13, .bold)).buttonStyle(.glass).frame(minHeight: 44)
            }
            if let message = model.refinementMessage { notice { Text(message) } }
            if let message = model.luggageMessage { notice { Text(message) } }
            if model.noteFailed { notice { Text("一言を読み取れませんでした。一言なしで探しています。") } }
            if !model.preferences.unhandled.isEmpty {
                notice { Text("未反映：" + model.preferences.unhandled.joined(separator: "・")) }
            }
            if model.usesPlanPlace { notice { Text("予定の場所から計算") } }
            if model.searchFailed || model.routeFailed {
                Button("一部の経路・場所を再検索") { revision += 1 }
                    .font(Theme.jp(12, .bold)).buttonStyle(.glass).frame(minHeight: 44)
            }
        }
        .multilineTextAlignment(.center)
    }

    private func notice<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .font(Theme.jp(12, .bold)).foregroundStyle(Theme.ink)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .glassEffect(.regular, in: .capsule)
    }

    @ViewBuilder private func destination(_ page: Page) -> some View {
        switch page {
        case let .detail(id):
            if let option = model.ways.first(where: { $0.id == id }), let input = model.input {
                detail(option, input: input)
            }
        case let .preview(id):
            if let option = model.ways.first(where: { $0.id == id }), let input = model.input {
                ScrollView {
                    ScenePreview(option: option, input: input, request: model.request, problem: problem,
                                 hoursPermit: model.hoursPermit(option), checkingHours: model.isCheckingHours(for: option)) {
                        apply(option, input: input)
                    }.padding(20)
                    if problem == .tooLate || problem == .changed {
                        Button(problem == .changed ? "閉じて旅程に戻る" : "もう一度探す") {
                            if problem == .changed { dismiss() } else { revision += 1 }
                        }
                    }
                }
                .toolbarVisibility(.visible, for: .navigationBar)
                .navigationTitle("旅程を確認").navigationBarTitleDisplayMode(.inline)
                .background(Theme.surface)
            }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .empty:
            message("条件を選んでください", detail: "歩ける範囲や、食べたいものから案を探します。") {
                action("条件を選ぶ", perform: startEditing)
            }
        case .searching:
            EmptyView()
        case let .needsInput(issue):
            message(issue.message, detail: "旅程で入力してから、もう一度開いてください。時刻や場所は推測で埋めません。") {}
        case .ready:
            results
        }
    }

    @ViewBuilder private var results: some View {
        if model.searchFailed || model.routeFailed {
            message("一部の情報を調べられませんでした", detail: "調べられた場所と経路だけで案を出しています。") {
                action("もう一度") { revision += 1 }
            }
        }
        if model.ways.isEmpty {
            message(model.searchFailed || model.routeFailed ? "案を作れませんでした" : "条件に合う案は見つかりませんでした",
                    detail: ["歩ける範囲と次の固定の予定を守って探しました。", model.luggageMessage.map { $0 + "。" }]
                        .compactMap(\.self).joined()) {
                action("条件を選び直す", perform: startEditing)
            }
        }
    }

    /// What ends the time: the fixed plan (with the stay before it), the stay's check-in, or the chosen length.
    private func caption(_ input: SceneInput) -> String {
        let stay = input.stay.flatMap { stay in
            stay.checkInMinutes.map { "\(DaySchedule.clock($0))から \(stay.title)" }
        }
        switch input.end {
        case let .plan(title, _):
            let isFixed = model.request.ahead(nowMinutes: input.nowMinutes)?.next?.fixedStartMinutes != nil
            let next = "\(DaySchedule.clock(input.endMinutes)) \(title)\(isFixed ? "（固定）" : "")"
            return stay.map { "次は \($0) ・ \(next)" } ?? "次は \(next)"
        case .checkIn:
            return "次は \(stay ?? "宿")（このあと時刻の決まった予定はありません）"
        case .chosen:
            return "このあと時刻の決まった予定はありません。すごす時間を選んでください"
        }
    }

    private func refresh() async {
        // 答える前に探し始めない。位置が分かっただけでも、この処理は呼ばれる。
        guard question == nil, !(origin == nil && location.isDenied) else { return }
        // 開いた直後は位置がまだ届いていないだけのことが多い。届けば、このtaskは作り直される。
        if origin == nil {
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
        }
        if refinement == nil {
            path = []; replacing = nil; position = .automatic; problem = nil
        }
        let minutes = Trip.minutes(of: RomyClock.now, on: RomyClock.now, calendar: .current) ?? 0
        await model.refresh(origin: origin, nowMinutes: minutes, usesPlanPlace: fromPlan, refinement: refinement)
        refinement = nil
    }

    /// 「この内容で旅程に入れる」: the itinerary changes only here, and only when it is still the one searched from.
    private func apply(_ option: SceneOption, input: SceneInput) {
        guard model.hoursPermit(option), !model.isCheckingHours(for: option) else { return }
        guard Calendar.current.isDateInToday(model.request.searchDate) else { problem = .tooLate; return }
        let minutes = Trip.minutes(of: RomyClock.now, on: RomyClock.now, calendar: .current) ?? input.nowMinutes
        switch SceneApply.make(
            way: option.way, request: model.request, searchedAtMinutes: input.nowMinutes, nowMinutes: minutes
        ) {
        case let .failure(reason): problem = reason
        case let .success(change): problem = onApply(change)
        }
    }

    private func action(_ title: String, perform: @escaping () -> Void) -> some View {
        Button(title, action: perform).font(Theme.jp(14, .bold)).frame(minHeight: 44).buttonStyle(.plain)
    }

    private func message<Actions: View>(_ title: String, detail: String,
                                        @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(Theme.jp(16, .bold))
            Text(detail).font(Theme.jp(13)).foregroundStyle(Theme.actionSecondary)
            actions()
        }
        .foregroundStyle(Theme.ink).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.base, in: .rect(cornerRadius: 18))
    }
}

/// 「あと何時間すごす？」: when nothing in the itinerary ends the time, the person chooses how long
/// (2026-10-29, るわさん「わからないならスライドバーで時間を決めれるようにして」). 30 minutes to 5 hours; the ways are
/// made again when the finger lets go.
private struct ChosenLengthSlider: View {
    @Binding var minutes: Int
    let onChosen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("あと").font(Theme.jp(13, .medium))
                Text(DurationText.text(minutes: minutes)).font(Theme.jp(20, .bold))
                Text("すごす").font(Theme.jp(13, .medium))
            }
            Slider(
                value: Binding(get: { Double(minutes) }, set: { minutes = Int($0) }),
                in: Double(ActionSceneModel.chosenRange.lowerBound)...Double(ActionSceneModel.chosenRange.upperBound),
                step: 30
            ) { Text("すごす時間") } minimumValueLabel: {
                Text("30分").font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
            } maximumValueLabel: {
                Text("5時間").font(Theme.jp(11)).foregroundStyle(Theme.actionSecondary)
            } onEditingChanged: { editing in
                if !editing { onChosen() }
            }
            .tint(Theme.ink)
            .accessibilityValue(DurationText.text(minutes: minutes))
        }
        .foregroundStyle(Theme.ink)
        .padding(14)
        .background(Theme.base, in: .rect(cornerRadius: 16))
    }
}

// 画面の位置と、差し替え対象の立ち寄り先を区別して持つ。
private extension ActionSceneSheet {
    var showsLengthControl: Bool {
        !model.ways.isEmpty && model.input?.end == .chosen && model.preferences.totalMinutes == nil
    }

    /// 旅程に終わりの時刻がないときだけ出す、すごす時間を変えるボタン。
    @ViewBuilder var lengthControl: some View {
        if showsLengthControl {
            Button(DurationText.text(minutes: model.chosenMinutes), systemImage: "clock") { editingLength = true }
                .font(Theme.jp(13, .medium)).buttonStyle(.glass).controlSize(.regular)
                .accessibilityLabel("すごす時間 " + DurationText.text(minutes: model.chosenMinutes))
                .accessibilityHint("すごす時間を変える")
                .popover(isPresented: $editingLength) {
                    ChosenLengthSlider(minutes: $model.chosenMinutes) {
                        editingLength = false
                        revision += 1
                    }.padding().presentationCompactAdaptation(.popover)
                }
        }
    }

    /// 「15:00 京都駅まで」。時間を自分で選んだときは、変えるボタンに出すので書かない。
    func untilText(_ input: SceneInput) -> String? {
        if let total = model.preferences.totalMinutes { return "上限 " + DurationText.text(minutes: total) }
        switch input.end {
        case let .plan(title, _): return "\(DaySchedule.clock(input.endMinutes)) \(title)まで"
        case .checkIn: return "\(DaySchedule.clock(input.endMinutes)) \(input.stay?.title ?? "宿")まで"
        case .chosen: return nil
        }
    }

    @ViewBuilder var conditionChips: some View {
        if !model.preferences.captions.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(Array(model.preferences.captions.enumerated()), id: \.offset) { index, caption in
                        Button {
                            UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                            model.removeCondition(at: index); refinement = nil; revision += 1
                        } label: {
                            Label(caption, systemImage: "xmark").font(Theme.jp(12, .medium))
                        }.buttonStyle(.glass).accessibilityLabel(caption + "の条件を外す")
                    }
                }
            }.scrollIndicators(.hidden)
        }
    }

    func refine(_ kind: ActionSceneModel.Refinement) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        refinement = kind; revision += 1
    }

    func detail(_ option: SceneOption, input: SceneInput) -> some View {
        ScrollView {
            SceneDetailLine(model: model, option: option, input: input, hoursAllowed: hoursConsent) {
                explainsHours = true
            }
            .padding(.horizontal, 20).padding(.bottom, 20)
        }
        .safeAreaInset(edge: .bottom) {
            Button("この案で旅程を確認") {
                UIImpactFeedbackGenerator(style: .soft).impactOccurred()
                problem = nil
                path.append(.preview(option.id))
            }
            .buttonStyle(.glassProminent).buttonSizing(.flexible)
            .controlSize(.large).tint(Theme.ink)
            .disabled(option.isUnavailable || !model.hoursPermit(option)
                      || model.isCheckingHours(for: option) || !option.way.fits)
            .padding(.horizontal, 20).padding(.bottom, 8)
        }
        .toolbarVisibility(.visible, for: .navigationBar)
        // 名前は次の画面の「戻る」の読み上げに使う。画面では、先頭の大きな文字が見出しになる。
        .navigationTitle("案の詳細").navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            if let index = option.way.steps.firstIndex(where: { $0.kind == .rest || $0.kind == .eat }) {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { replace(index) } label: {
                        Text(option.way.seatKind == .eat ? "別の食事先" : "別のカフェ").font(Theme.jp(14, .medium))
                    }
                    .tint(Theme.ink)
                    .disabled(option.isUnavailable)
                    .accessibilityLabel(option.way.seatKind == .eat ? "別の食事先を探す" : "別のカフェを探す")
                }
            }
        }
        .sheet(item: $replacing) { stop in
            SceneReplacementSheet(model: model, option: option, index: stop.id)
        }
        .background(Theme.surface)
        .task(id: "\(option.way.seatPlace?.scenePlaceKey ?? "")-\(hoursConsent)") {
            if hoursConsent { await model.checkHours(for: option) }
            else if !promptedHours { promptedHours = true; explainsHours = true }
        }
    }

    func replace(_ index: Int) {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        replacing = StopSelection(id: index)
    }

    var refreshKey: String {
        "\(fromPlan || chosenOrigin != nil || location.location != nil)-\(fromPlan)-\(revision)"
    }

    enum Page: Hashable { case detail(String), preview(String) }
    struct StopSelection: Identifiable { let id: Int }
}

// 探す前の質問と、探している間の画面。
private extension ActionSceneSheet {
    var needsOrigin: Bool {
        origin == nil && (location.isDenied || (question == nil && model.phase == .needsInput(.needsLocation)))
    }

    var rangeOptions: [WalkRange] {
        let now = Trip.minutes(of: RomyClock.now, on: RomyClock.now, calendar: .current) ?? 0
        return WalkRange.options(availableMinutes: model.request.availableMinutes(
            nowMinutes: now, chosenMinutes: model.chosenMinutes
        ))
    }

    var selectedRange: WalkRange {
        WalkRange.closest(to: strength, in: rangeOptions) ?? WalkRange(strength: .cannotWalk, minutes: 0)
    }

    /// 休むとき以外は歩く範囲を聞かないので、いつもの範囲を使う。
    var usesChosenRange: Bool {
        switch question {
        case .walk, .foodAfterWalk: true
        case .food: false
        case nil: model.states.contains(.tired)
        }
    }

    var questionAfterWalk: SceneQuestion? {
        .afterWalk(extras: extras, canReadNote: OnDeviceIntake.isAvailable)
    }

    var circleMeters: Double? {
        guard origin != nil else { return nil }
        if question == nil, let input = model.input { return ActionScene.searchRadius(for: input) }
        return usesChosenRange ? selectedRange.meters : rangeOptions.last?.meters
    }

    var rangeScreen: some View {
        let options = rangeOptions
        let selected = selectedRange
        return SceneRangeScreen(
            center: origin ?? (needsOrigin ? model.request.currentPlace : nil),
            widestMeters: options.map(\.meters).max() ?? 0,
            selectedMeters: circleMeters,
            // 近くだけの円は4分とほとんど重なるので、選んだときだけ出す。
            others: question == .walk
                ? options.filter { !$0.isNearby && abs($0.minutes - selected.minutes) > 1 } : [],
            dots: question == nil ? model.searchDots : []
        ) {
            if needsOrigin {
                SceneOriginCard(
                    hasPlanPlace: model.request.currentPlace != nil, isDenied: location.isDenied,
                    onUsePlan: { fromPlan = true }, onChoose: { choosingOrigin = true },
                    onRetry: retryLocation
                )
            } else if question == .walk {
                WalkRangeCard(options: options, selected: selected, strength: $strength, extras: $extras,
                              asksFood: questionAfterWalk != nil, onNext: finishWalk)
            } else if question == .food {
                FoodQuestionCard(note: $editedNote, range: nil, onSearch: searchForFood)
            } else if question == .foodAfterWalk {
                FoodQuestionCard(note: $editedNote, range: selected, onSearch: searchByWalk)
            } else {
                SceneSearchingCard(
                    title: origin == nil ? "現在地を確認しています" : searchingTitle,
                    detail: "\(usesChosenRange ? selected.summary : "歩ける範囲で") ・ 場所と徒歩の道を確認中",
                    progress: model.wishProgress,
                    foundCount: announcesFound && model.phase == .ready && !model.ways.isEmpty ? model.ways.count : nil
                )
            }
        }
        .overlay(alignment: .topTrailing) {
            SceneCloseButton(action: close).padding(SceneCloseButton.insets)
        }
        .overlay(alignment: .topLeading) {
            if question == .foodAfterWalk, !needsOrigin {
                SceneBackButton { ask(.walk) }.padding(SceneCloseButton.insets)
            }
        }
    }

    var searchingTitle: String {
        if model.states.isSuperset(of: [.tired, .hungry]) { return "食べて休める所を探しています" }
        if model.states.contains(.tired) { return "休める所を探しています" }
        return model.states.contains(.hungry) ? "食べられる所を探しています" : "荷物を預けられる所を探しています"
    }

    func startEditing() {
        editedNote = model.note
        strength = model.strength ?? .little
        extras = model.states.subtracting([.tired])
        isEditing = true
        question = .editing(model.states, canReadNote: OnDeviceIntake.isAvailable)
    }

    func close() {
        if isEditing, question != nil, !needsOrigin { question = nil } else { dismiss() }
    }

    var isPresentingSearch: Bool { question == nil && presentedSearch != searchCount }

    /// 出発する場所が決まってから数え始める。
    var presentingID: Int? { isPresentingSearch && origin != nil ? searchCount : nil }

    /// 近くの検索は一瞬で終わることがある。画面が切り替わるだけだと探したことが伝わらないので、
    /// 見つけた店の点が出そろうまでは見せる。その間に終わらない検索には、待ち時間を足さない。
    func presentSearch() async {
        guard let id = presentingID else { return }
        announcesFound = false
        let clock = ContinuousClock()
        var shownUntil = clock.now + .seconds(1.2)
        var hasDots = false
        while model.phase == .searching || clock.now < shownUntil {
            if !hasDots, !model.searchDots.isEmpty {
                hasDots = true
                shownUntil = max(shownUntil, clock.now + .seconds(1.4))
            }
            try? await Task.sleep(for: .milliseconds(50))
            guard !Task.isCancelled else { return }
        }
        if model.phase == .ready, !model.ways.isEmpty {
            withAnimation(reduceMotion ? nil : .snappy) { announcesFound = true }
            try? await Task.sleep(for: .seconds(0.8))
            guard !Task.isCancelled else { return }
        }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) { presentedSearch = id }
    }

    func ask(_ next: SceneQuestion) {
        withAnimation(reduceMotion ? nil : .snappy) { question = next }
    }

    func finishWalk() {
        if let next = questionAfterWalk {
            ask(next)
        } else {
            // 「何か食べる」を外したのに、前に書いた品で探し続けないようにする。
            if !extras.contains(.hungry) { editedNote = "" }
            searchByWalk()
        }
    }

    func searchByWalk() {
        // 選択肢は時間とともに変わる。押したときに見えていた範囲で探す。
        strength = selectedRange.strength
        search(states: extras.union([.tired]), strength: strength)
    }

    func searchForFood() {
        search(states: [.hungry], strength: nil)
    }

    func search(states: Set<ActionState>, strength: TiredStrength?) {
        model.edit(states: states, strength: strength,
                   note: editedNote.trimmingCharacters(in: .whitespacesAndNewlines))
        refinement = nil
        question = nil
        searchCount += 1
        revision += 1
    }

    func retryLocation() {
        if location.isDenied, let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        } else {
            location.start()
            revision += 1
        }
    }
}
