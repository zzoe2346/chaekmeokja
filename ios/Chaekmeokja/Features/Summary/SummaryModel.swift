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
    /// 주 버튼(SEO-232).
    static var confirmTitle: String { String(localized: .summaryDismiss) }

    /// 지난 독서를 책 상세에서 다시 보는 중. 알림 묻기 같은 독서 직후의 일을 하지 않고, 아래 버튼은 "닫기"다.
    let isRevisit: Bool

    /// 아래 버튼 글자. 독서 직후는 "마치기", 다시 보기는 "닫기".
    var confirmButtonTitle: String { isRevisit ? String(localized: .summaryRevisitClose) : Self.confirmTitle }

    private(set) var phase: Phase = .loading
    /// 받지 못하면 nil(제목 줄 없음).
    private(set) var bookTitle: String?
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
    /// 결산 공유 영상 만들기. 테스트는 가짜로 바꾼다.
    @ObservationIgnored private let shareMaker: @MainActor () -> any FinishShareMaking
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

    /// 방금 확정한 문장. 저장 순서(먼저 남긴 것 먼저). 결산의 울림·인생문장 칸이 쓴다. 받지 못했으면 비어 칸이 없다.
    private(set) var feelingItems: [FeelingItem] = []
    /// 방금 확정한 문장의 쪽수(문장 ID → 쪽). 쪽수가 없는 문장은 빠진다. 인생문장 카드가 쓴다.
    private(set) var feelingPages: [String: Int] = [:]
    /// 방금 확정한 문장의 울림(문장 ID → 1~5). 울림을 고르지 않은 문장은 빠진다. 결산 울림·인생문장 칸이 쓴다.
    private(set) var feelingRatings: [String: Int] = [:]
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
        config: @escaping @MainActor () -> AppConfig? = { nil },
        shareMaker: @escaping @MainActor () -> any FinishShareMaking = { FinishShareMaker() },
        isRevisit: Bool = false
    ) {
        self.isRevisit = isRevisit
        self.shareMaker = shareMaker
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

    /// 스캔으로 만든 세션(서버 `scan`). 독서 시간을 재지 않았으니 머리의 큰 분 숫자를 그리지 않는다.
    var hidesReadTime: Bool { summary?.scan == true }

    // MARK: 보이는 값

    private var savedCount: Int { summary?.savedCount ?? 0 }

    var readTimeText: String { ReadTime.text(seconds: summary?.readSeconds ?? 0) }

    /// 문장 줄의 쪽수 "132쪽". 쪽수가 없으면 nil.
    func pageText(_ item: FeelingItem) -> String? {
        feelingPages[item.id].map { String(localized: .summaryRecentPage(String($0))) }
    }

    var statusTitle: String? {
        phase == .failed ? String(localized: .summaryFailedLoad) : nil
    }

    // MARK: 결산(SEO-278, 한 장)

    /// 한 장 결산의 칸.
    enum WrapPage: Hashable, CaseIterable {
        /// 읽은 시간(검은 머리).
        case time
        /// 남긴 문장의 울림 막대 5개.
        case levels
        /// 이번 독서의 인생문장(울림이 가장 높은 문장).
        case life
        /// 이번 독서에서 남긴 문장 목록.
        case sentences
    }

    /// 보이는 칸, 순서대로. 읽은 시간 칸은 늘 있다. 방금 남긴 문장이 없으면 울림·인생문장·문장 목록 칸이 없다.
    var wrapPages: [WrapPage] {
        var pages: [WrapPage] = [.time]
        if !feelingItems.isEmpty { pages += [.levels, .life, .sentences] }
        return pages
    }

    // MARK: 결산 진동(시제품 `ProtoHaptics`)

    /// 결산에서 울리는 진동 하나.
    enum WrapHaptic: Equatable {
        /// 큰 숫자가 여섯 칸 오를 때마다 가볍게(selection).
        case tick
        /// 큰 숫자를 다 셌을 때. 숫자는 묵직함 단계(`DSHaptic.level`).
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

    /// 첫 장 큰 숫자 아래 줄. "문장 N개를 남겼어요", 남긴 문장이 없으면 "이번 독서를 마쳤어요".
    var wrapLeadText: String {
        savedCount > 0 ? String(localized: .summaryWrapSavedLead(savedCount)) : String(localized: .summaryTitleDone)
    }

    /// 문장 목록 칸에 보이는 문장. 남긴 순서대로 앞에서 `DSWrapLayout.maxSentences`개.
    var wrapSentences: [FeelingItem] { Array(feelingItems.prefix(DSWrapLayout.maxSentences)) }
    /// 문장 목록 칸 머리의 개수 "5개".
    var wrapSentenceCountText: String { String(localized: .summaryWrapCount(feelingItems.count)) }
    /// 문장 목록 줄의 울림. 고르지 않았으면 nil.
    func rating(_ item: FeelingItem) -> Int? { feelingRatings[item.id] }

    /// 이 독서의 책. 결산 공유가 책의 제목, 저자, 표지를 `DataStore`에서 읽는다.
    @ObservationIgnored private var bookId: String?

    /// 머리의 날짜(세션을 시작한 날). 세션을 받지 못하면 nil.
    private(set) var sessionDate: Date?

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
    /// 고른 문장이 울림 5(인생문장)인지. 칸 제목이 바뀐다.
    var isLifeLevel: Bool { lifeSentenceRating == 5 }

    /// 인생문장 장의 제목. 울림 5면 "이번 독서의 인생문장", 아니면 "가장 크게 울린 문장".
    var lifeTitle: String {
        isLifeLevel ? String(localized: .summaryWrapLifeTitle) : String(localized: .summaryWrapBestTitle)
    }

    /// 울림 장 제목 "남긴 문장 N개의 울림".
    var levelsTitle: String { String(localized: .summaryWrapLevelsTitle(feelingItems.count)) }
    /// 울림 막대 이름 5개.
    var levelNames: [String] { FeelingCopy.levels.map(\.name) }

    // MARK: 결산 공유

    /// 열린 결산 공유 시트. nil이면 닫혀 있다.
    private(set) var share: FinishShareModel?

    /// "공유하기"를 보이는지. 요약과 책 제목, 방금 남긴 문장까지 받았을 때만(문장 시안이 문장을 쓴다).
    var canShare: Bool { phase == .loaded && summary != nil && bookTitle != nil && sentencesReady }

    /// 방금 남긴 문장 받기가 끝났는지(받지 못했거나 남긴 문장이 없어도 끝난 것).
    private(set) var sentencesReady = false

    /// 공유 영상에 들어갈 값. 이번 독서 요약, 방금 남긴 문장과 그 울림, 책 제목과 표지로 만든다.
    var shareData: FinishShareData? {
        guard let summary else { return nil }
        return FinishShareData.make(
            sessionDate: sessionDate, summary: summary, book: bookId.flatMap(store.bookDetail(id:)), bookId: bookId,
            fallbackTitle: bookTitle,
            sentences: feelingItems.map { FinishShareData.Sentence(text: $0.text, rating: feelingRatings[$0.id]) })
    }

    /// "공유하기". 공유 시트를 연다. 시안은 첫 시안(`style`이 있으면 그 시안)에서 시작하고, 시트에서 고른다.
    func openShare(style: FinishShareStyle = .first) {
        guard canShare, share == nil, let data = shareData else { return }
        share = FinishShareModel(data: data, style: style, maker: shareMaker())
    }

    /// 공유 시트 닫기.
    func closeShare() {
        share = nil
    }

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
        // 다시 보기에서는 묻지 않는다. 독서 직후에 한 번만 묻는다.
        guard !isRevisit, summary?.askNotification == true, !didStartNotifyAsk else { return }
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
        DSMotion.perform { isNotifyWheelOpen.toggle() }
    }

    func pickNotifyTime(_ time: ReviewTime) {
        notifyTime = time
    }

    /// "좋아요". S17 알림 켜기와 같은 권한 규칙. 허락이면 등록 뒤 시간과 함께 켠다.
    func acceptNotify() async {
        guard isNotifyAskPresented, !isNotifySaving else { return }
        isNotifySaving = true
        defer { isNotifySaving = false }
        DSMotion.perform { notifyError = nil }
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
            DSMotion.perform { notifyError = Self.notifySaveFailed }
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
        sessionDate = session.startedAt
        bookId = session.bookId
        guard let bookId = session.bookId else { return }
        let title = try? await store.loadBook(id: bookId).title
        // 요약보다 늦게 온 책 제목이 머리 줄에 툭 튀어나오지 않게.
        DSMotion.perform { bookTitle = title }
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
        guard !didStartFeelingItems else { return }
        guard savedCount > 0 else {
            DSMotion.perform { sentencesReady = true }
            return
        }
        didStartFeelingItems = true
        // 늦게 받은 문장 카드와 공유 버튼은 떠오르며 나타난다(결산이 뜬 뒤에 온다).
        defer { DSMotion.perform { sentencesReady = true } }
        guard let session = await session(), let bookId = session.bookId else { return }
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
        for highlight in collected.prefix(savedCount).reversed() {
            guard let detail = try? await store.loadHighlight(id: highlight.id) else { continue }
            items.append(FeelingItem(id: detail.id, text: detail.text))
            pages[detail.id] = detail.page
            ratings[detail.id] = detail.feeling?.rating
        }
        DSMotion.perform {
            feelingRatings = ratings
            feelingPages = pages
            feelingItems = items
        }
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
