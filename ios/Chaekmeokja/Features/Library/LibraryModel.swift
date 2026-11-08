import APIClient
import Foundation
import Observation

/// 서재(S03) 화면 모델. 칸을 그릴 값과 불러오기 상태를 갖는다.
@MainActor
@Observable
final class LibraryModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    /// 보여 줄 내용(받은 값 또는 연결이 없을 때 캐시).
    private(set) var library: Library?
    /// 연결이 없어 캐시를 보이는 중.
    private(set) var isOffline = false
    private var isPendingExpanded = false
    private var hasAppeared = false
    /// 마지막으로 시작한 불러오기 번호. 늦게 온 옛 응답이 새 응답을 덮지 않게 한다.
    private var loadNumber = 0

    private let libraryAPI: any LibraryAPI
    private let cache: LibraryCache
    private let userID: String
    private let isSignedIn: @MainActor () -> Bool

    /// - Parameters:
    ///   - userID: 캐시 이름. 비어 있으면 캐시를 읽지도 쓰지도 않는다(사용자를 가를 수 없다).
    ///   - isSignedIn: 응답이 왔을 때 아직 로그인해 있는지. 로그아웃 뒤 온 응답은 캐시에 쓰지 않는다.
    init(
        libraryAPI: any LibraryAPI,
        cache: LibraryCache,
        userID: String,
        isSignedIn: @escaping @MainActor () -> Bool = { true }
    ) {
        self.libraryAPI = libraryAPI
        self.cache = cache
        self.userID = userID
        self.isSignedIn = isSignedIn
    }

    // MARK: 불러오기

    /// 서재가 처음 보일 때. 탭을 오가도 다시 부르지 않는다.
    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        await load()
    }

    /// 당겨서 새로 고침.
    func refresh() async { await load() }

    /// 앱이 앞으로 왔을 때.
    func sceneBecameActive() async { await load() }

    /// "다시 해 보기".
    func retry() async { await load() }

    private func load() async {
        loadNumber += 1
        let number = loadNumber
        if library == nil {
            phase = .loading
        }
        let result: Result<Library, any Error>
        do {
            result = .success(try await libraryAPI.library())
        } catch {
            result = .failure(error)
        }
        guard number == loadNumber else { return }
        if Task.isCancelled {
            // 탭을 옮겨 `.task`가 취소됨. 실패로 보지 않고 다음에 보일 때 다시 부른다.
            if library == nil { hasAppeared = false }
            return
        }
        switch result {
        case .success(let fresh):
            library = fresh
            isOffline = false
            phase = .loaded
            if !userID.isEmpty, isSignedIn() {
                cache.save(fresh, userID: userID)
            }
        case .failure(APIError.network):
            if library == nil, !userID.isEmpty, let cached = cache.load(userID: userID) {
                library = cached
            }
            isOffline = library != nil
            phase = library == nil ? .failed : .loaded
        case .failure:
            isOffline = false
            phase = library == nil ? .failed : .loaded
        }
    }

    // MARK: 상태

    var offlineBanner: String? {
        isOffline ? "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요" : nil
    }

    var canStartReading: Bool { phase == .loaded && !isOffline }

    var startReadingHint: String? {
        isOffline ? "연결되면 독서를 시작할 수 있어요" : nil
    }

    // MARK: 칸

    var visiblePending: [Library.Pending] {
        let pending = library?.pending ?? []
        return isPendingExpanded ? pending : Array(pending.prefix(2))
    }

    var morePendingText: String? {
        let count = library?.pending.count ?? 0
        guard !isPendingExpanded, count > 2 else { return nil }
        return "\(count - 2)개 더 보기"
    }

    func expandPending() {
        isPendingExpanded = true
    }

    func titleText(for item: Library.Pending) -> String {
        switch item.kind {
        case .review: "되짚어 보기"
        case .action: "해보기 고르기"
        case .unknown: "이어서 하기"
        }
    }

    func chipText(for item: Library.Pending) -> String {
        switch item.kind {
        case .review: "\(item.remainingPhotoCount ?? 0)장 남음"
        case .action: "제안 \(item.suggestionCount ?? 0)개"
        case .unknown: ""
        }
    }

    var readingBooks: [Library.ReadingBook] { library?.readingBooks ?? [] }

    var todayReview: Library.TodayReview? { library?.todayReview }

    var todayReviewSourceText: String? {
        guard let highlight = todayReview?.highlight else { return nil }
        if let page = highlight.page {
            return "\(highlight.bookTitle) \(page)쪽"
        }
        return highlight.bookTitle
    }

    var recentHighlights: [Library.RecentHighlight] { library?.recentHighlights ?? [] }

    var finishedBooksText: String? {
        let count = library?.finishedBookCount ?? 0
        return count > 0 ? "다 읽은 책 \(count)권" : nil
    }

    var isEmptyLibrary: Bool { (library?.readingBookTotal ?? 0) == 0 }

    func relativeText(for date: Date, now: Date = .now) -> String {
        RelativeDay.text(for: date, now: now, timeZone: .current)
    }
}

extension LibraryModel: CustomStringConvertible {
    /// 문장 본문을 담지 않는다.
    nonisolated var description: String { "LibraryModel" }
}
