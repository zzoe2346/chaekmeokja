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

    // 끝 시트(감상 → 알림 묻기, SEO-208)
    /// 방금 확정한 문장 하나.
    struct FeelingItem: Identifiable, Equatable {
        let id: String
        let text: String
    }

    /// 끝 시트의 단계.
    enum EndStep: Equatable {
        /// 감상. `index`는 `feelingItems`의 자리.
        case feeling(index: Int)
        case notify
    }

    /// 방금 확정한 문장. 저장 순서(먼저 남긴 것 먼저). 받지 못했으면 비어 감상 단계가 없다.
    private(set) var feelingItems: [FeelingItem] = []
    /// 방금 확정한 문장의 쪽수(문장 ID → 쪽). 쪽수가 없는 문장은 빠진다. "방금 남긴 문장" 줄이 쓴다.
    private(set) var feelingPages: [String: Int] = [:]
    /// 끝 시트가 보이는 단계. nil이면 끝 시트가 없다.
    private(set) var endStep: EndStep?
    /// 문장마다 감상 편집 상태. 끝 시트를 열 때 만든다.
    private var feelingEditors: [String: FeelingEditor] = [:]
    /// 끝 시트를 열 때 알림 묻기가 남아 있었다. 단계 점의 수가 시트를 닫는 동안 바뀌지 않게 둔다.
    private var includesNotifyStep = false
    @ObservationIgnored private var didStartFeelingItems = false
    /// 요약을 받은 뒤 감상할 문장과 알림 묻기를 정하는 중. 그사이 닫기를 누르면 다 정한 뒤 연다.
    @ObservationIgnored private var isPreparingEndFlow = false
    @ObservationIgnored private var wantsEndFlow = false
    @ObservationIgnored private var didClose = false
    /// 끝 시트 닫기·밀어 닫기의 저장과 "나중에". 먼저 온 쪽이 한 번 시작한다(SEO-237).
    @ObservationIgnored private var endSheetSaving: Task<Void, Never>?
    /// `GET /sessions/{id}` 한 번을 책 제목과 감상할 문장이 같이 쓴다.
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

    /// "방금 남긴 문장" 칸. 감상 시트용으로 받은 문장 그대로라 따로 부르지 않는다. 못 받으면 비어 칸이 없다.
    var recentSentences: [FeelingItem] { feelingItems }
    var showsRecentSentences: Bool { !recentSentences.isEmpty }

    /// 문장 줄의 쪽수 "132쪽". 쪽수가 없으면 nil.
    func pageText(_ item: FeelingItem) -> String? {
        feelingPages[item.id].map { String(localized: .summaryRecentPage(String($0))) }
    }

    var statusTitle: String? {
        phase == .failed ? String(localized: .summaryFailedLoad) : nil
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
            // 감상할 문장과 알림 묻기를 다 정한 뒤 끝 시트를 열 수 있다.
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

    // MARK: 감상할 문장

    /// 방금 확정한 문장. 이 책의 문장 목록(최신순)에서 앞의 `savedCount`개를 저장 순서로 뒤집는다.
    /// 요약에는 문장 ID가 없고, 이 세션의 문장이 이 책에서 가장 최근이다. 받지 못하면 감상 단계 없이 간다.
    /// 감상 저장은 세 칸을 통째로 덮어쓰므로, 문장마다 상세(`GET /highlights/{id}`)를 받아 이미 남긴 감상에서 시작한다.
    /// 상세를 받지 못한 문장은 덮어쓸 수 있어 뺀다.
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
        for highlight in collected.prefix(savedCount).reversed() {
            guard let detail = try? await store.loadHighlight(id: highlight.id) else { continue }
            items.append(FeelingItem(id: detail.id, text: detail.text))
            pages[detail.id] = detail.page
        }
        feelingPages = pages
        feelingItems = items
    }

    // MARK: 끝 시트

    /// 끝 시트를 띄우는지. 알림 단계는 좋아요·나중에로 묻기가 끝나면 내린다.
    var isEndSheetPresented: Bool {
        switch endStep {
        case .feeling: true
        case .notify: isNotifyAskPresented
        case nil: false
        }
    }

    /// 감상 단계의 지금 문장.
    var currentFeelingItem: FeelingItem? {
        guard case .feeling(let index) = endStep, feelingItems.indices.contains(index) else { return nil }
        return feelingItems[index]
    }

    /// 감상 단계의 지금 문장 편집 상태. 한 문장 안에서는 같은 것을 돌려준다.
    var currentFeelingEditor: FeelingEditor? {
        currentFeelingItem.flatMap { feelingEditors[$0.id] }
    }

    /// 감상 마지막 문장인지("다 했어요").
    var isLastFeeling: Bool {
        guard case .feeling(let index) = endStep else { return false }
        return index == feelingItems.count - 1
    }

    /// 단계 점의 지금 칸(0부터). 알림 단계는 감상 문장 뒤.
    var endStepIndex: Int {
        switch endStep {
        case .feeling(let index): index
        case .notify: feelingItems.count
        case nil: 0
        }
    }

    /// 단계 점의 수. 감상 문장 수와 알림 묻기 한 칸.
    var endStepCount: Int {
        feelingItems.count + (includesNotifyStep ? 1 : 0)
    }

    private func openEndFlow() {
        guard endStep == nil, !didClose else { return }
        includesNotifyStep = isNotifyAskPresented
        if !feelingItems.isEmpty {
            let maxLength = config()?.feelingMemoMaxLength
            feelingEditors = Dictionary(
                feelingItems.map { ($0.id, FeelingEditor(highlightId: $0.id, store: store, memoMaxLength: maxLength)) },
                uniquingKeysWith: { first, _ in first })
            endStep = .feeling(index: 0)
        } else if isNotifyAskPresented {
            endStep = .notify
        } else {
            close(notice: nil)
        }
    }

    /// "다음 문장"·"다 했어요". 바로 다음 장으로 넘기고, 넘긴 문장의 한 줄 감상을 저장한다.
    func nextFeeling() async {
        guard case .feeling(let index) = endStep else { return }
        let editor = currentFeelingEditor
        DSMotion.perform(DSMotion.gentle) {
            if index + 1 < feelingItems.count {
                endStep = .feeling(index: index + 1)
            } else {
                finishFeelings()
            }
        }
        await editor?.saveMemo()
    }

    /// "건너뛰기". 감상 단계를 끝낸다. 쓰던 한 줄 감상도 보내지 않는다.
    func skipFeelings() {
        guard case .feeling = endStep else { return }
        DSMotion.perform(DSMotion.gentle) { finishFeelings() }
    }

    /// 감상이 끝났다. 알림 묻기가 남았으면 같은 시트의 알림 단계로, 아니면 시트를 내린다.
    private func finishFeelings() {
        endStep = isNotifyAskPresented ? .notify : nil
    }

    /// 앱을 내릴 때. 쓰던 한 줄 감상을 저장한다. 단계는 그대로.
    func saveCurrentMemo() async {
        await currentFeelingEditor?.saveMemo()
    }

    /// 닫기와 아래로 밀어 닫기. 쓰던 한 줄 감상을 저장하고, 알림 묻기가 남았으면 "나중에"와 같게 끝낸다.
    /// 밀어 닫으면 `endSheetDidDismiss`가 먼저 와서 이 일을 시작할 수 있다. 그때는 그 일이 끝나기를 기다린다.
    func dismissEndSheet() async {
        // 알림 저장 중에는 닫지 않는다. 결과(권한 거절 안내)를 받은 뒤 닫는다.
        guard !isNotifySaving else { return }
        await (takeEndSheet() ?? endSheetSaving)?.value
    }

    /// 끝 시트가 다 닫힌 뒤. 세션 화면을 닫는다(ADR 0039). 권한을 거절했으면 그 안내를 서재에 띄운다.
    /// 밀어 닫으면 시트 binding이 띄운 `dismissEndSheet`보다 이것이 먼저 온다. 그래서 여기서도 저장을 시작한다(SEO-237).
    func endSheetDidDismiss() {
        _ = takeEndSheet()
        endStep = nil
        close(notice: permissionNotice)
    }

    /// 끝 시트를 거두고, 쓰던 한 줄 감상 저장과 "나중에"를 한 번 시작한다. 이미 거뒀으면 nil.
    /// 편집 상태는 지금 잡는다(뒤늦게 돌면 `endStep`이 비어 잡을 수 없다).
    private func takeEndSheet() -> Task<Void, Never>? {
        guard endStep != nil else { return nil }
        let editor = currentFeelingEditor
        endStep = nil
        let task = Task {
            await editor?.saveMemo()
            await declineNotify()
        }
        endSheetSaving = task
        return task
    }

    // MARK: 나가기

    /// 요약의 "닫기". 감상할 문장이나 알림 묻기가 남았으면 끝 시트를 연다. 실패 중에도 나갈 수 있다(갇히지 않게).
    func confirm() {
        guard phase == .loaded else {
            close(notice: nil)
            return
        }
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
