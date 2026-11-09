import APIClient
import Foundation
import Observation

/// 독서 완료 요약(S11, `v2-Summary`).
@MainActor
@Observable
final class SummaryModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    static let notFoundNotice = "독서를 찾지 못했어요"
    static let actionsFootnote = "해보기 탭에서 언제든 다시 볼 수 있어요"

    private(set) var phase: Phase = .loading
    /// 받지 못하면 nil(제목 줄 없음).
    private(set) var bookTitle: String?
    private(set) var summary: SessionSummary?

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let summaryAPI: any SessionSummaryAPI
    @ObservationIgnored private let sessionAPI: any SessionReadingAPI
    @ObservationIgnored private let bookDetailAPI: any BookDetailAPI
    @ObservationIgnored private let onClose: @MainActor (_ notice: String?) -> Void
    @ObservationIgnored private var didAppear = false
    @ObservationIgnored private var isLoading = false

    init(
        sessionId: String,
        summaryAPI: any SessionSummaryAPI,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        onClose: @escaping @MainActor (_ notice: String?) -> Void
    ) {
        self.sessionId = sessionId
        self.summaryAPI = summaryAPI
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.onClose = onClose
    }

    // MARK: 보이는 값

    private var savedCount: Int { summary?.savedCount ?? 0 }

    var titleText: String {
        savedCount > 0 ? "오늘 먹은 문장 \(savedCount)개" : "오늘의 독서를 마쳤어요"
    }

    var readTimeText: String { ReadTime.text(seconds: summary?.readSeconds ?? 0) }
    var photoCountText: String { "\(summary?.photoCount ?? 0)장" }
    var savedCountText: String { "\(savedCount)개" }
    var actions: [SessionSummaryAction] { summary?.actions ?? [] }
    var showsActions: Bool { !actions.isEmpty }
    var actionCountText: String { "\(actions.count)개" }

    var statusTitle: String? {
        phase == .failed ? "요약을 불러오지 못했어요" : nil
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

    /// "다시 해 보기".
    func retry() async {
        await loadSummary()
    }

    private func loadSummary() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        phase = .loading
        do {
            summary = try await summaryAPI.summary(sessionId: sessionId)
            phase = .loaded
            await summaryDidLoad()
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

    /// 요약을 그린 뒤 할 일(알림 묻기 단위가 채운다).
    private func summaryDidLoad() async {}

    private func loadBookTitle() async {
        guard let session = try? await sessionAPI.session(id: sessionId) else { return }
        bookTitle = try? await bookDetailAPI.bookDetail(id: session.bookId).title
    }

    // MARK: 나가기

    /// "확인". 실패 중에도 나갈 수 있다(갇히지 않게).
    func confirm() {
        onClose(nil)
    }
}
