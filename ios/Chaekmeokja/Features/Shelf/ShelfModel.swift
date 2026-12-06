import APIClient
import DesignSystem
import Foundation
import Observation

/// 서재 탭(표지 책장) 화면 모델. 읽는 책과 다 읽은 책을 끝까지 받아 3권씩 선반에 꽂는다.
/// 책 값(제목, 문장 수)은 `DataStore`에서 ID로 읽어 책 상세에서 고친 것이 바로 보인다(ADR 0038).
@MainActor
@Observable
final class ShelfModel {
    /// 위 캡슐 거르기.
    enum Filter: Equatable, CaseIterable {
        case reading
        case finished

        var status: BookStatus {
            switch self {
            case .reading: .reading
            case .finished: .finished
            }
        }
    }

    /// 선반 한 줄에 꽂는 책 수.
    static let booksPerShelf = 3

    private(set) var phase: LoadPhase = .loading
    private(set) var filter: Filter = .reading
    /// 서재 탭 스택. 표지를 누르면 책 상세(S15)를 쌓는다.
    var path: [AppRoute] = []

    private var readingIds: [String] = []
    private var finishedIds: [String] = []
    private var loadNumber = 0
    private let store: DataStore
    private let bookAddAPI: any BookAddAPI
    private let bookTitleMaxLength: Int?
    private let bookAuthorMaxLength: Int?
    private let bookSearchAPI: (any BookSearchAPI)?

    /// 책 추가 시트(S04). 위 + 버튼이 연다. 책만 더하고 독서는 시작하지 않는다.
    var isBookAddPresented = false
    private(set) var bookAdd: BookAddModel?

    /// - Parameters:
    ///   - bookTitleMaxLength: `GET /app-config`의 `bookTitleMaxLength`. 책 추가 시트에 넘긴다.
    init(
        store: DataStore,
        bookAddAPI: any BookAddAPI = NoBookAddAPI(),
        bookTitleMaxLength: Int? = nil,
        bookAuthorMaxLength: Int? = nil,
        bookSearchAPI: (any BookSearchAPI)? = nil
    ) {
        self.bookSearchAPI = bookSearchAPI
        self.store = store
        self.bookAddAPI = bookAddAPI
        self.bookTitleMaxLength = bookTitleMaxLength
        self.bookAuthorMaxLength = bookAuthorMaxLength
    }

    // MARK: 불러오기

    /// 서재 탭이 보일 때마다 부른다. 홈에서 독서를 마치거나 책 상세에서 상태를 바꿨을 수 있어 늘 다시 받는다.
    /// 이미 보이는 책장이 있으면 불러오는 중으로 바꾸지 않는다.
    func onAppear() async { await load() }

    /// 당겨서 새로 고침, "다시 해 보기".
    func refresh() async { await load() }

    private func load() async {
        loadNumber += 1
        let number = loadNumber
        let hasShelf = phase == .loaded
        if !hasShelf { phase = .loading }
        async let reading = allIds(status: .reading)
        async let finished = allIds(status: .finished)
        let (readingResult, finishedResult) = await (reading, finished)
        guard number == loadNumber else { return }
        guard let readingResult, let finishedResult else {
            // 받던 책장이 있으면 그대로 둔다.
            if !hasShelf { phase = .failed }
            return
        }
        DSMotion.perform {
            readingIds = readingResult
            finishedIds = finishedResult
            phase = .loaded
        }
    }

    /// `nextCursor`가 nil일 때까지 받는다. 실패하면 nil.
    private func allIds(status: BookStatus) async -> [String]? {
        var ids: [String] = []
        var seen: Set<String> = []
        var cursors: Set<String> = []
        var cursor: String?
        repeat {
            guard let page = try? await store.loadBooks(status: status, cursor: cursor, limit: nil) else { return nil }
            // 쪽 사이에 목록이 밀려 같은 책이 두 번 와도 하나만 꽂는다.
            ids += page.items.map(\.id).filter { seen.insert($0).inserted }
            cursor = page.nextCursor
            // 같은 커서가 다시 오면 끝없이 돌지 않게 멈춘다.
            if let next = cursor, !cursors.insert(next).inserted { break }
        } while cursor != nil
        return ids
    }

    // MARK: 거르기

    func select(_ filter: Filter) {
        guard filter != self.filter else { return }
        DSMotion.perform { self.filter = filter }
    }

    var readingBooks: [Book] { readingIds.compactMap { store.book(id: $0) } }
    var finishedBooks: [Book] { finishedIds.compactMap { store.book(id: $0) } }

    /// 지금 거른 책.
    var books: [Book] { filter == .reading ? readingBooks : finishedBooks }

    /// 캡슐 이름 "읽는 중 N", "다 읽음 N".
    func filterTitle(_ filter: Filter) -> String {
        switch filter {
        case .reading: String(localized: .shelfFilterReading(readingBooks.count))
        case .finished: String(localized: .shelfFilterFinished(finishedBooks.count))
        }
    }

    /// 선반 줄. 3권씩, 마지막 줄은 모자랄 수 있다.
    var shelves: [[Book]] {
        stride(from: 0, to: books.count, by: Self.booksPerShelf).map {
            Array(books[$0..<min($0 + Self.booksPerShelf, books.count)])
        }
    }

    /// 지금 거른 칸에 책이 없을 때 안내.
    struct EmptyCopy: Equatable {
        let title: String
        let message: String
    }

    var emptyCopy: EmptyCopy? {
        guard phase == .loaded, books.isEmpty else { return nil }
        switch filter {
        case .reading:
            return EmptyCopy(
                title: String(localized: .shelfEmptyReadingTitle), message: String(localized: .shelfEmptyReadingMessage)
            )
        case .finished:
            return EmptyCopy(
                title: String(localized: .shelfEmptyFinishedTitle),
                message: String(localized: .shelfEmptyFinishedMessage))
        }
    }

    // MARK: 가기

    func openBook(id: String) {
        path.append(.book(id))
    }

    func openSettings() {
        path.append(.settings)
    }

    // MARK: 책 추가

    /// 위 + 버튼. 시트가 이미 떠 있으면 다시 열지 않는다.
    func addBook() {
        guard !isBookAddPresented else { return }
        bookAdd = BookAddModel(
            bookAddAPI: bookAddAPI,
            titleMaxLength: bookTitleMaxLength,
            authorMaxLength: bookAuthorMaxLength,
            onAdded: { [weak self] in self?.bookAdded() },
            onOpenBook: { [weak self] id in self?.openDuplicateBook(id: id) },
            bookSearchAPI: bookSearchAPI,
            coverURL: { [store] id in store.book(id: id)?.coverUrl }
        )
        isBookAddPresented = true
    }

    /// 201. 시트를 닫고, 새 책이 읽는 중 칸에 꽂히게 다시 받는다.
    private func bookAdded() {
        isBookAddPresented = false
        DSMotion.perform { filter = .reading }
        Task { await load() }
    }

    /// 같은 책 안내의 "책 보기". 시트를 닫고 그 책 상세를 쌓는다.
    private func openDuplicateBook(id: String) {
        isBookAddPresented = false
        openBook(id: id)
    }
}

extension ShelfModel: CustomStringConvertible {
    /// 책 제목을 담지 않는다.
    nonisolated var description: String { "ShelfModel" }
}
