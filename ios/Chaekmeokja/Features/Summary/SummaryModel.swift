import APIClient
import DesignSystem
import Foundation
import Observation

/// 독서 완료 요약(S11, `v2-Summary`).
@MainActor
@Observable
final class SummaryModel {
    typealias Phase = LoadPhase

    static var notFoundNotice: String { String(localized: .summaryNotFound) }
    static var actionsFootnote: String { String(localized: .summaryActionsFootnote) }
    /// 주 버튼(SEO-232).
    static var confirmTitle: String { String(localized: .summaryDismiss) }
    /// 방금 확정한 문장 칸의 제목(SEO-232).
    static var recentSentencesTitle: String { String(localized: .summaryRecentTitle) }

    private(set) var phase: Phase = .loading
    /// 받지 못하면 nil(제목 줄 없음).
    private(set) var bookTitle: String?
    /// 책 칩 색 번호(세션 `bookId`, SEO-232). 세션을 받지 못하면 nil(칩 없음).
    private(set) var bookPaletteIndex: Int?
    private(set) var summary: SessionSummary?
    /// 요약이 처음 뜬 횟수. 화면의 success 햅틱 트리거라 다시 받아도 한 번만 오른다(SEO-232).
    private(set) var successFeedbackCount = 0

    // 알림 시간 묻기(`v2-SummaryNotify`, ACT-06)
    private(set) var isNotifyAskPresented = false
    private(set) var notifyTime = ReviewTime(hour: 21, minute: 0)
    /// 시간 줄을 누르면 휠을 편다.
    private(set) var isNotifyWheelOpen = false
    private(set) var notifyError: String?
    /// 좋아요·나중에 요청이 도는 중. 그동안 둘 다 막는다. (위험: 동시성)
    private(set) var isNotifySaving = false
    /// 권한을 거절했을 때 요약 아래 안내.
    private(set) var permissionNotice: String?

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let summaryAPI: any SessionSummaryAPI
    @ObservationIgnored private let sessionAPI: any SessionReadingAPI
    @ObservationIgnored private let store: DataStore
    @ObservationIgnored private let onClose: @MainActor (_ notice: String?) -> Void
    @ObservationIgnored private var didAppear = false
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private let meAPI: any MeAPI
    @ObservationIgnored private let settingsAPI: any SettingsAPI
    @ObservationIgnored private let notificationAuthorizer: any NotificationAuthorizing
    @ObservationIgnored private let registerPush: @MainActor () -> Void
    @ObservationIgnored private let config: @MainActor () -> AppConfig?
    /// 이 화면에서 알림 묻기를 한 번 시작했다. 다시 받은 요약으로 또 묻지 않는다.
    @ObservationIgnored private var didStartNotifyAsk = false

    // 끝 시트(알림 묻기, SEO-208). 감상은 되짚어 보기 바로 뒤 울림 장(SEO-275)으로 옮겼다.
    /// 방금 확정한 문장 하나.
    struct FeelingItem: Identifiable, Equatable {
        let id: String
        let text: String
    }

    /// 끝 시트의 단계.
    enum EndStep: Equatable {
        case notify
    }

    /// 방금 확정한 문장. 저장 순서(먼저 남긴 것 먼저). "방금 남긴 문장" 칸이 쓴다. 받지 못했으면 비어 칸이 없다.
    private(set) var feelingItems: [FeelingItem] = []
    /// 방금 확정한 문장의 쪽수(문장 ID → 쪽). 쪽수가 없는 문장은 빠진다. "방금 남긴 문장" 줄이 쓴다.
    private(set) var feelingPages: [String: Int] = [:]
    /// 방금 확정한 문장의 울림(문장 ID → 1~5). 울림을 고르지 않은 문장은 빠진다. 결산 울림 장과 인생문장 장이 쓴다.
    private(set) var feelingRatings: [String: Int] = [:]
    /// 방금 확정한 문장의 감정(문장 ID → 고른 순서). 감상이 없는 문장은 빠진다. 인생문장 카드 아래 줄이 쓴다.
    private(set) var feelingEmotions: [String: [FeelingEmotion]] = [:]
    /// 끝 시트가 보이는 단계. nil이면 끝 시트가 없다.
    private(set) var endStep: EndStep?
    @ObservationIgnored private var didStartFeelingItems = false
    /// 요약을 받은 뒤 방금 남긴 문장과 알림 묻기를 정하는 중. 그사이 닫기를 누르면 다 정한 뒤 연다.
    @ObservationIgnored private var isPreparingEndFlow = false
    @ObservationIgnored private var wantsEndFlow = false
    @ObservationIgnored private var didClose = false
    /// 끝 시트 닫기·밀어 닫기의 "나중에". 먼저 온 쪽이 한 번 시작한다(SEO-237).
    @ObservationIgnored private var endSheetSaving: Task<Void, Never>?
    /// `GET /sessions/{id}` 한 번을 책 제목과 방금 남긴 문장이 같이 쓴다.
    @ObservationIgnored private var sessionTask: Task<ReadingSession?, Never>?

    init(
        sessionId: String,
        summaryAPI: any SessionSummaryAPI,
        sessionAPI: any SessionReadingAPI,
        store: DataStore,
        onClose: @escaping @MainActor (_ notice: String?) -> Void,
        meAPI: any MeAPI = NoMeAPI(),
        settingsAPI: any SettingsAPI = NoSettingsAPI(),
        notificationAuthorizer: any NotificationAuthorizing = NoNotificationAuthorizer(),
        registerPush: @escaping @MainActor () -> Void = {},
        config: @escaping @MainActor () -> AppConfig? = { nil }
    ) {
        self.meAPI = meAPI
        self.settingsAPI = settingsAPI
        self.notificationAuthorizer = notificationAuthorizer
        self.registerPush = registerPush
        self.config = config
        self.sessionId = sessionId
        self.summaryAPI = summaryAPI
        self.sessionAPI = sessionAPI
        self.store = store
        self.onClose = onClose
    }

    // MARK: 보이는 값

    private var savedCount: Int { summary?.savedCount ?? 0 }

    /// 제목 윗줄 "이번 독서에서". 남긴 문장이 없으면 한 줄 제목이라 nil(SEO-232).
    var titleLeadText: String? {
        savedCount > 0 ? String(localized: .summaryTitleLead) : nil
    }

    /// 제목 아랫줄 "남긴 문장 N개". 0개면 "이번 독서를 마쳤어요" 한 줄.
    var titleText: String {
        savedCount > 0 ? String(localized: .summaryTitleSaved(savedCount)) : String(localized: .summaryTitleDone)
    }

    var readTimeText: String { ReadTime.text(seconds: summary?.readSeconds ?? 0) }
    var photoCountText: String { String(localized: .summaryPhotoCount(summary?.photoCount ?? 0)) }
    var savedCountText: String { String(localized: .summarySavedCount(savedCount)) }

    /// 숫자 칸 셋(`StatLine`): 읽은 시간, 찍은 사진, 남긴 문장.
    var stats: [StatLine.Item] {
        [
            StatLine.Item(value: readTimeText, label: String(localized: .summaryStatReadTime)),
            StatLine.Item(value: photoCountText, label: String(localized: .summaryStatPhotos)),
            StatLine.Item(value: savedCountText, label: String(localized: .summaryStatSaved)),
        ]
    }

    var actions: [SessionSummaryAction] { summary?.actions ?? [] }
    var showsActions: Bool { !actions.isEmpty }
    var actionCountText: String { String(localized: .summaryActionCount(actions.count)) }

    /// "방금 남긴 문장" 칸. 못 받으면 비어 칸이 없다.
    var recentSentences: [FeelingItem] { feelingItems }
    var showsRecentSentences: Bool { !recentSentences.isEmpty }

    /// 문장 줄의 쪽수 "132쪽". 쪽수가 없으면 nil.
    func pageText(_ item: FeelingItem) -> String? {
        feelingPages[item.id].map { String(localized: .summaryRecentPage(String($0))) }
    }

    var statusTitle: String? {
        phase == .failed ? String(localized: .summaryFailedLoad) : nil
    }

    // MARK: 결산 장(SEO-278)

    /// 위로 한 장씩 넘기는 결산 장.
    enum WrapPage: Hashable, CaseIterable {
        /// 읽은 시간.
        case time
        /// 남긴 문장의 울림 막대 5개.
        case levels
        /// 이번 독서의 인생문장(울림이 가장 높은 문장).
        case life
        /// 문장에서 꺼낸 해보기.
        case actions
    }

    /// 보이는 장, 순서대로. 읽은 시간 장은 늘 있다. 방금 남긴 문장이 없으면 울림·인생문장 장이 없고,
    /// 해보기가 없으면 해보기 장이 없다.
    var wrapPages: [WrapPage] {
        var pages: [WrapPage] = [.time]
        if !feelingItems.isEmpty { pages += [.levels, .life] }
        if showsActions { pages.append(.actions) }
        return pages
    }

    // MARK: 결산 장 진동(시제품 `ProtoHaptics`)

    /// 결산 장에서 울리는 진동 하나.
    enum WrapHaptic: Equatable {
        /// 큰 숫자가 여섯 칸 오를 때마다 가볍게(selection).
        case tick
        /// 장에 들어와 등장할 때와 큰 숫자를 다 셌을 때. 숫자는 묵직함 단계(`DSHaptic.level`).
        case landing(Int)
        /// "마치기"(success).
        case finish
    }

    /// 진동 한 번. `number`가 1씩 올라 같은 진동이 이어져도 화면이 다시 울린다.
    struct WrapHapticEvent: Equatable {
        let number: Int
        let haptic: WrapHaptic
    }

    /// 마지막 진동. 화면의 `.sensoryFeedback(trigger:)`가 본다.
    private(set) var wrapHapticEvent: WrapHapticEvent?

    private func emit(_ haptic: WrapHaptic) {
        wrapHapticEvent = WrapHapticEvent(number: (wrapHapticEvent?.number ?? 0) + 1, haptic: haptic)
    }

    /// 장에 들어와 등장이 시작될 때 화면이 부른다. 울림·해보기 장은 2단계, 인생문장 장은 5단계로 울린다.
    /// 읽은 시간 장은 큰 숫자를 다 센 뒤 울린다(`countUpMinutes`).
    func pageDidSettle(_ page: WrapPage) {
        switch page {
        case .time: break
        case .levels, .actions: emit(.landing(2))
        case .life: emit(.landing(5))
        }
    }

    /// 첫 장 큰 숫자 아래 줄. "문장 N개를 남겼어요", 남긴 문장이 없으면 "이번 독서를 마쳤어요".
    var wrapLeadText: String {
        savedCount > 0 ? String(localized: .summaryWrapSavedLead(savedCount)) : String(localized: .summaryTitleDone)
    }

    /// 해보기 장 아래 안내.
    static var wrapActionsNote: String { String(localized: .summaryWrapActionsNote) }

    /// 인생문장 카드 아래 줄 조각: 쪽, 울림 이름, 고른 감정. 화면은 중앙점 없이 띄어 잇는다.
    var lifeMetaParts: [String] {
        guard let item = lifeSentence else { return [] }
        var parts: [String] = []
        if let page = pageText(item) { parts.append(page) }
        if let level = lifeLevelName { parts.append(level) }
        parts += (feelingEmotions[item.id] ?? []).map(FeelingCopy.emotionTitle)
        return parts
    }

    /// 지금 장. 화면 세로 넘김의 `scrollPosition(id:)`가 읽고, 멈추면 `showPage`로 알린다.
    private(set) var currentPage: WrapPage? = .time
    /// 장을 넘긴 횟수. 화면의 selection 햅틱 트리거.
    private(set) var pageFeedbackCount = 0

    /// 스크롤이 멈춘 장. 다른 장이면 지금 장을 바꾸고 햅틱을 한 번 울린다.
    func showPage(_ page: WrapPage?) {
        guard let page, page != currentPage else { return }
        currentPage = page
        pageFeedbackCount += 1
    }

    /// 위 진행 막대. 장마다 한 칸, 지금 장까지 찬다.
    var progressFilled: [Bool] {
        let pages = wrapPages
        let current = pages.firstIndex(of: currentPage ?? .time) ?? 0
        return pages.indices.map { $0 <= current }
    }

    /// 첫 장의 큰 숫자. 읽은 시간을 분으로(버림).
    var readMinutes: Int { (summary?.readSeconds ?? 0) / 60 }
    /// 지금 보이는 큰 숫자. 0에서 `readMinutes`까지 세어 올라간다.
    private(set) var shownMinutes = 0

    /// 큰 숫자를 0부터 `readMinutes`까지 올린다. 첫 장이 보일 때 화면이 부른다.
    /// 시제품처럼 여섯 칸마다 가볍게 울리고, 다 세면 묵직하게(4단계) 한 번 울린다.
    func countUpMinutes() async {
        for (index, value) in Self.countSteps(to: readMinutes).enumerated() {
            if Task.isCancelled { return }
            shownMinutes = value
            if index % Self.tickEvery == 0 { emit(.tick) }
            if value < readMinutes { try? await Task.sleep(for: Self.countInterval) }
        }
        shownMinutes = readMinutes
        emit(.landing(4))
    }

    /// 세어 올리는 한 칸의 간격(시제품 22ms). 칸 수가 정해져 있어 긴 독서도 1초 남짓에 끝난다.
    private static let countInterval: Duration = .milliseconds(22)
    /// 세어 올리는 칸 수의 위 끝. 이 분까지는 시제품처럼 1분씩 센다.
    private static let maxCountSteps = 48
    /// 세는 동안 가볍게 울리는 칸 간격.
    private static let tickEvery = 6

    /// 0부터 `minutes`까지 세어 올라가는 값. 칸이 많으면 고르게 건너뛴다.
    static func countSteps(to minutes: Int) -> [Int] {
        guard minutes > 0 else { return [0] }
        let steps = min(minutes, maxCountSteps)
        return (0...steps).map { minutes * $0 / steps }
    }

    /// 울림 막대 5개. [0]이 울림 1(스쳐 감), [4]가 울림 5(인생문장). 울림을 고르지 않은 문장은 세지 않는다.
    var levelCounts: [Int] {
        let ratings = feelingItems.compactMap { feelingRatings[$0.id] }
        return (1...5).map { level in ratings.filter { $0 == level }.count }
    }

    /// 인생문장 장의 문장. 울림이 가장 높은 문장 하나, 같으면 먼저 남긴 문장. 울림이 없는 문장은 가장 낮게 친다.
    var lifeSentence: FeelingItem? {
        var best: FeelingItem?
        var bestRating = -1
        for item in feelingItems {
            let rating = feelingRatings[item.id] ?? 0
            if rating > bestRating {
                best = item
                bestRating = rating
            }
        }
        return best
    }

    /// 인생문장 장 문장의 울림. 고르지 않았으면 nil.
    var lifeSentenceRating: Int? { lifeSentence.flatMap { feelingRatings[$0.id] } }
    /// 울림 5(인생문장)라 금색 테두리를 쓰는지.
    var isLifeSentenceGold: Bool { lifeSentenceRating == 5 }

    /// 인생문장 장의 제목. 울림 5면 "이번 독서의 인생문장", 아니면 "가장 크게 울린 문장".
    var lifeTitle: String {
        isLifeSentenceGold ? String(localized: .summaryWrapLifeTitle) : String(localized: .summaryWrapBestTitle)
    }

    /// 인생문장의 울림 이름(예: "인생문장"). 울림을 고르지 않았으면 nil.
    var lifeLevelName: String? {
        lifeSentenceRating.flatMap { rating in
            FeelingCopy.levels.indices.contains(rating - 1) ? FeelingCopy.levels[rating - 1].name : nil
        }
    }

    /// 울림 장 제목 "남긴 문장 N개의 울림".
    var levelsTitle: String { String(localized: .summaryWrapLevelsTitle(feelingItems.count)) }
    /// 울림 막대 이름 5개.
    var levelNames: [String] { FeelingCopy.levels.map(\.name) }

    /// 첫 장 숫자 칸 둘: 찍은 사진, 남긴 문장. 읽은 시간은 큰 숫자로 따로 보인다.
    var wrapStats: [StatLine.Item] { Array(stats.dropFirst()) }

    // MARK: 불러오기

    /// 화면이 뜰 때. 요약과 책 제목을 함께 받는다. 다시 나타나도 다시 부르지 않는다.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        async let title: Void = loadBookTitle()
        await loadSummary()
        await title
    }

    /// "다시 해 보기". 책 제목을 못 받았으면 함께 다시 받는다(요약과 같이 실패했을 수 있다).
    func retry() async {
        guard bookTitle == nil else {
            await loadSummary()
            return
        }
        async let title: Void = loadBookTitle()
        await loadSummary()
        await title
    }

    private func loadSummary() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        phase = .loading
        do {
            summary = try await summaryAPI.summary(sessionId: sessionId)
            phase = .loaded
            if successFeedbackCount == 0 { successFeedbackCount = 1 }
            // 방금 남긴 문장과 알림 묻기를 다 정한 뒤 끝 시트를 열 수 있다.
            isPreparingEndFlow = true
            async let items: Void = loadFeelingItems()
            await summaryDidLoad()
            await items
            isPreparingEndFlow = false
            if wantsEndFlow {
                wantsEndFlow = false
                openEndFlow()
            }
        } catch {
            // 화면이 내려가 취소된 것은 실패가 아니다. 다시 뜨면 다시 부른다.
            if Task.isCancelled {
                didAppear = false
                return
            }
            if case APIError.server(404, _, _) = error {
                onClose(Self.notFoundNotice)
            } else {
                phase = .failed
            }
        }
    }

    /// 요약을 그린 뒤. 처음 문장을 남긴 세션이면 알림 시간을 한 번 묻는다.
    private func summaryDidLoad() async {
        guard summary?.askNotification == true, !didStartNotifyAsk else { return }
        didStartNotifyAsk = true
        // 받지 못하면 켜져 있지 않은 것으로 보고 묻는다. 놓치면 다시 묻지 않으므로 묻는 쪽으로 틀린다.
        let me = try? await meAPI.me()
        if me?.settings.reviewEnabled == true {
            // 켠 사람에게 켜겠냐고 묻지 않는다.
            _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
            return
        }
        let time = me.flatMap { ReviewTime(serverValue: $0.settings.reviewTime) } ?? ReviewTime(hour: 21, minute: 0)
        notifyTime = timeStep.aligned(time)
        isNotifyAskPresented = true
    }

    // MARK: 알림 묻기

    private var timeStep: ReviewTimeStep { ReviewTimeStep(minutes: config()?.reviewTimeStepMinutes) }

    var notifyTimeText: String { notifyTime.displayText }
    var notifyMinuteOptions: [Int] { timeStep.minuteOptions }
    var notifyStepText: String { String(localized: .summaryNotifyStep(timeStep.text)) }

    static let notifySaveFailed = ErrorText.failed(.save)
    static var permissionDeniedNotice: String { String(localized: .summaryPermissionDenied) }

    func toggleNotifyWheel() {
        isNotifyWheelOpen.toggle()
    }

    func pickNotifyTime(_ time: ReviewTime) {
        notifyTime = time
    }

    /// "좋아요". S17 알림 켜기와 같은 권한 규칙. 허락이면 등록 뒤 시간과 함께 켠다.
    func acceptNotify() async {
        guard isNotifyAskPresented, !isNotifySaving else { return }
        isNotifySaving = true
        defer { isNotifySaving = false }
        notifyError = nil
        let granted = await NotificationPermission.granted(notificationAuthorizer)
        guard granted else {
            // 권한이 없으면 켜지 않는다(ios-settings와 같음). 물은 것만 남긴다.
            isNotifyAskPresented = false
            permissionNotice = Self.permissionDeniedNotice
            _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
            return
        }
        registerPush()
        let change = SettingsChange(
            reviewEnabled: true, reviewTime: notifyTime.serverValue, timeZone: TimeZone.current.identifier,
            notificationAsked: true)
        do {
            _ = try await settingsAPI.updateSettings(change)
            isNotifyAskPresented = false
        } catch {
            // 켜려던 사용자만 다시 할 기회를 준다. (위험: 부분실패)
            notifyError = Self.notifySaveFailed
        }
    }

    /// "나중에"와 시트 내림. 물은 것만 한 번 보내고, 실패해도 다시 보내지 않는다.
    func declineNotify() async {
        guard isNotifyAskPresented, !isNotifySaving else { return }
        isNotifyAskPresented = false
        isNotifySaving = true
        defer { isNotifySaving = false }
        _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
    }

    private func loadBookTitle() async {
        guard let session = await session() else { return }
        bookPaletteIndex = BookCoverPalette.index(for: session.bookId)
        bookTitle = try? await store.loadBook(id: session.bookId).title
    }

    /// 세션 한 번. 같이 부르면 같은 요청을 기다린다. 받지 못했으면 다음에 다시 부른다.
    private func session() async -> ReadingSession? {
        if let sessionTask {
            let session = await sessionTask.value
            if session != nil { return session }
        }
        let api = sessionAPI
        let id = sessionId
        let task = Task<ReadingSession?, Never> { try? await api.session(id: id) }
        sessionTask = task
        return await task.value
    }

    // MARK: 방금 남긴 문장

    /// 방금 확정한 문장. 이 책의 문장 목록(최신순)에서 앞의 `savedCount`개를 저장 순서로 뒤집는다.
    /// 요약에는 문장 ID가 없고, 이 세션의 문장이 이 책에서 가장 최근이다. 받지 못하면 칸이 없다.
    /// 문장마다 상세(`GET /highlights/{id}`)를 받아 쪽수를 읽는다. 상세를 받지 못한 문장은 뺀다.
    private func loadFeelingItems() async {
        guard !didStartFeelingItems, savedCount > 0 else { return }
        didStartFeelingItems = true
        guard let bookId = await session()?.bookId else { return }
        var collected: [Highlight] = []
        var cursor: String?
        repeat {
            guard let page = try? await store.loadHighlights(bookId: bookId, query: nil, cursor: cursor) else { break }
            collected += page.items
            cursor = page.nextCursor
        } while collected.count < savedCount && cursor != nil
        var items: [FeelingItem] = []
        var pages: [String: Int] = [:]
        var ratings: [String: Int] = [:]
        var emotions: [String: [FeelingEmotion]] = [:]
        for highlight in collected.prefix(savedCount).reversed() {
            guard let detail = try? await store.loadHighlight(id: highlight.id) else { continue }
            items.append(FeelingItem(id: detail.id, text: detail.text))
            pages[detail.id] = detail.page
            ratings[detail.id] = detail.feeling?.rating
            emotions[detail.id] = detail.feeling?.emotions
        }
        feelingRatings = ratings
        feelingEmotions = emotions
        feelingPages = pages
        feelingItems = items
    }

    // MARK: 끝 시트

    /// 끝 시트(알림 묻기)를 띄우는지. 좋아요·나중에로 묻기가 끝나면 내린다.
    var isEndSheetPresented: Bool {
        endStep == .notify && isNotifyAskPresented
    }

    /// 알림을 물어야 하면 끝 시트를 열고, 아니면 끝 시트 없이 닫는다.
    private func openEndFlow() {
        guard endStep == nil, !didClose else { return }
        if isNotifyAskPresented {
            endStep = .notify
        } else {
            close(notice: nil)
        }
    }

    /// 닫기와 아래로 밀어 닫기. 알림 묻기를 "나중에"와 같게 끝낸다.
    /// 밀어 닫으면 `endSheetDidDismiss`가 먼저 와서 이 일을 시작할 수 있다. 그때는 그 일이 끝나기를 기다린다.
    func dismissEndSheet() async {
        // 알림 저장 중에는 닫지 않는다. 결과(권한 거절 안내)를 받은 뒤 닫는다.
        guard !isNotifySaving else { return }
        await (takeEndSheet() ?? endSheetSaving)?.value
    }

    /// 끝 시트가 다 닫힌 뒤. 세션 화면을 닫는다(ADR 0039). 권한을 거절했으면 그 안내를 서재에 띄운다.
    /// 밀어 닫으면 시트 binding이 띄운 `dismissEndSheet`보다 이것이 먼저 온다. 그래서 여기서도 "나중에"를 시작한다(SEO-237).
    func endSheetDidDismiss() {
        _ = takeEndSheet()
        endStep = nil
        close(notice: permissionNotice)
    }

    /// 끝 시트를 거두고 "나중에"를 한 번 시작한다. 이미 거뒀으면 nil.
    private func takeEndSheet() -> Task<Void, Never>? {
        guard endStep != nil else { return nil }
        endStep = nil
        let task = Task { await declineNotify() }
        endSheetSaving = task
        return task
    }

    // MARK: 나가기

    /// 요약의 "닫기". 알림 묻기가 남았으면 끝 시트를 연다. 실패 중에도 나갈 수 있다(갇히지 않게).
    func confirm() {
        guard phase == .loaded else {
            close(notice: nil)
            return
        }
        if wrapHapticEvent?.haptic != .finish { emit(.finish) }
        guard !isPreparingEndFlow else {
            wantsEndFlow = true
            return
        }
        openEndFlow()
    }

    private func close(notice: String?) {
        guard !didClose else { return }
        didClose = true
        onClose(notice)
    }
}
