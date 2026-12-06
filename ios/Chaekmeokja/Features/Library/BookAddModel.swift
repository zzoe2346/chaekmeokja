import APIClient
import DesignSystem
import Foundation
import Observation

/// 책 추가 시트(S04, `v2-BookAdd`) 화면 모델.
@MainActor
@Observable
final class BookAddModel {
    /// `.add`는 서재에 넣기만, `.addAndStart`는 넣고 곧바로 독서를 시작한다(SES-01). 버튼 이름은 둘 다 "추가".
    enum Mode: Equatable {
        case add
        case addAndStart
    }

    let mode: Mode
    var title = "" {
        didSet {
            clearRejection()
            // 고른 책의 제목을 고치면 다른 책이다. 표지와 ISBN을 버린다.
            if let picked, title != picked.title { self.picked = nil }
        }
    }
    var author = "" {
        didSet { clearRejection() }
    }
    /// 제목 아래 문구(409, 422, 연결 실패).
    private(set) var message: String?
    /// 201을 받아 시트를 닫을 때 true.
    private(set) var didFinish = false
    private var isSending = false
    /// 409를 받은 뒤 제목이나 저자를 고치기 전까지 true.
    private var isDuplicate = false
    /// 같은 책 안내의 그 책. 서버가 `details.bookId`를 주었을 때만 있다.
    private(set) var duplicateBookId: String?
    /// 같은 책 안내 줄에 그릴 제목. 409를 받은 제목(같은 책이라 서재의 제목과 같다).
    private var duplicateTitle = ""

    /// 같은 책 안내 줄(작은 표지, 제목, 오류 한 줄). 누르면 책 보기(SEO-231).
    struct DuplicateBook: Equatable {
        let bookId: String
        let title: String
        let paletteIndex: Int
    }

    /// 책 검색 결과(제목 칸 아래 목록). 검색을 끄거나 고르면 빈다.
    private(set) var searchResults: [FoundBook] = []
    /// 검색 결과에서 고른 책. 넣을 때 표지 주소, ISBN, 출판사를 함께 보낸다.
    private(set) var picked: FoundBook?
    /// 마지막으로 검색한 말. 같은 말을 다시 찾지 않는다.
    private var searchedQuery = ""

    private let bookAddAPI: any BookAddAPI
    private let bookSearchAPI: (any BookSearchAPI)?
    private let titleMaxLength: Int?
    private let authorMaxLength: Int?
    private let onAdded: @MainActor () -> Void
    private let onOpenBook: @MainActor (String) -> Void
    private let sessionStartAPI: any SessionStartAPI
    private let onStarted: @MainActor (String) -> Void
    private let onStartFailed: @MainActor (String) -> Void
    private var isStarting = false

    /// - Parameters:
    ///   - titleMaxLength: `GET /app-config`의 `bookTitleMaxLength`. nil이면 앱에서 막지 않고 서버의 422를 보인다.
    ///   - onAdded: 201 뒤 부른다.
    ///   - onOpenBook: 같은 책 안내의 "책 보기". 부르는 쪽이 시트를 닫고 그 책 상세(S15)를 연다.
    ///   - onStarted: 세션을 시작했거나(201) 이미 열린 세션이 있을 때(409) 그 세션 ID로 부른다.
    ///   - onStartFailed: 시트가 닫힌 뒤(시작 모드 201 뒤) 세션 시작이 실패했을 때 보일 문구로 부른다.
    ///   - bookSearchAPI: 책 검색. nil이면(app-config `bookSearchEnabled`가 꺼짐) 직접 입력만 한다.
    init(
        bookAddAPI: any BookAddAPI,
        titleMaxLength: Int?,
        authorMaxLength: Int?,
        onAdded: @escaping @MainActor () -> Void = {},
        onOpenBook: @escaping @MainActor (String) -> Void = { _ in },
        mode: Mode = .add,
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        onStarted: @escaping @MainActor (String) -> Void = { _ in },
        onStartFailed: @escaping @MainActor (String) -> Void = { _ in },
        bookSearchAPI: (any BookSearchAPI)? = nil
    ) {
        self.bookSearchAPI = bookSearchAPI
        self.onStartFailed = onStartFailed
        self.mode = mode
        self.sessionStartAPI = sessionStartAPI
        self.onStarted = onStarted
        self.bookAddAPI = bookAddAPI
        self.titleMaxLength = titleMaxLength
        self.authorMaxLength = authorMaxLength
        self.onAdded = onAdded
        self.onOpenBook = onOpenBook
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedAuthor: String { author.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 제목이나 저자에 공백 아닌 글자가 있는지. 닫을 때 버릴지 묻는다(LIB-03).
    var isDirty: Bool { !trimmedTitle.isEmpty || !trimmedAuthor.isEmpty }

    /// 제목 칸 아래 `"<글자 수> / <최대>"`(app-config `bookTitleMaxLength`). 상한을 받지 못했으면 nil(SEO-231).
    var titleCounterText: String? {
        titleMaxLength.map { String(localized: .libraryAddTitleCounter(trimmedTitle.count, $0)) }
    }

    /// 제목이 상한을 넘었는지. 글자 수를 경고색으로 보인다.
    var isTitleOverLimit: Bool { titleMaxLength.map { trimmedTitle.count > $0 } ?? false }

    /// 같은 책이고 그 책의 ID를 알 때 제목 칸 아래에 보이는 그 책 줄.
    var duplicateBook: DuplicateBook? {
        duplicateBookId.map {
            DuplicateBook(bookId: $0, title: duplicateTitle, paletteIndex: BookCoverPalette.index(for: $0))
        }
    }

    /// 주 버튼 일(책 넣기, 시작 모드면 이어지는 독서 시작까지)이 도는 중. 버튼 글자 옆에 작은 돌림표(SEO-231).
    var isBusy: Bool { isSending }

    /// "추가" 버튼. 길이는 서버처럼 글자 수(Character)로 센다.
    var canAdd: Bool {
        guard !isSending, !didFinish, !isDuplicate, !trimmedTitle.isEmpty else { return false }
        if let titleMaxLength, trimmedTitle.count > titleMaxLength { return false }
        if let authorMaxLength, trimmedAuthor.count > authorMaxLength { return false }
        return true
    }

    func add() async {
        guard canAdd else { return }
        isSending = true
        defer { isSending = false }
        message = nil
        do {
            let book = try await bookAddAPI.addBook(
                title: trimmedTitle,
                author: trimmedAuthor.isEmpty ? nil : trimmedAuthor,
                found: picked
            )
            didFinish = true
            // 책은 이미 서재에 들어갔다. 시트를 닫고 서재를 다시 부른 뒤 시작한다.
            onAdded()
            if mode == .addAndStart {
                await start(bookId: book.id)
            }
        } catch BookAddError.duplicate(let existingBookId) {
            showDuplicate(bookId: existingBookId)
        } catch  where ServerErrorCode(error) == .bookDuplicate {
            showDuplicate(bookId: nil)
        } catch {
            message = ErrorText.message(for: error, failed: .add)
        }
    }

    /// 검색을 쓰는지. 제목 칸 아래 결과 목록을 그린다.
    var isSearchEnabled: Bool { bookSearchAPI != nil }

    /// 제목 칸의 말로 책을 찾는다. 화면이 글자를 멈추고 잠시 뒤 부른다.
    /// 두 글자 미만이거나 이미 고른 책이면 찾지 않는다. 실패하면 결과를 비우고 직접 입력을 그대로 둔다.
    func search() async {
        guard let bookSearchAPI else { return }
        let query = trimmedTitle
        guard picked == nil, query.count >= 2 else {
            searchResults = []
            searchedQuery = ""
            return
        }
        guard query != searchedQuery else { return }
        searchedQuery = query
        do {
            let found = try await bookSearchAPI.searchBooks(query: query)
            guard !Task.isCancelled, query == trimmedTitle else { return }
            searchResults = found
        } catch {
            searchResults = []
            searchedQuery = ""
        }
    }

    /// 검색 결과 한 권을 고른다. 제목과 저자를 채우고 목록을 닫는다.
    func pick(_ book: FoundBook) {
        picked = book
        title = book.title
        author = book.authors.joined(separator: ", ")
        searchResults = []
        searchedQuery = ""
    }

    /// 고른 책의 표지 주소. 제목 칸 옆 작은 표지에 쓴다.
    var pickedCoverURL: URL? { picked?.coverUrl }

    func openDuplicate() {
        guard let duplicateBookId else { return }
        onOpenBook(duplicateBookId)
    }

    /// 같은 책 안내의 "그 책으로 독서 시작"(LIB-03). 같은 책의 ID를 알 때만 보인다.
    var showsStartDuplicate: Bool { duplicateBookId != nil }

    func startDuplicate() async {
        guard let duplicateBookId else { return }
        await start(bookId: duplicateBookId)
    }

    /// 세션 시작. 실패 문구는 시트가 떠 있으면 시트에, 이미 닫혔으면(시작 모드 201 뒤) 서재에 보인다.
    /// 책은 이미 서재에 있으니 서재에서 독서 시작을 다시 누르면 된다.
    private func start(bookId: String) async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        let failure: String
        do {
            let session = try await sessionStartAPI.startSession(bookId: bookId)
            onStarted(session.id)
            return
        } catch SessionStartError.alreadyOpen(let sessionId) {
            onStarted(sessionId)
            return
        } catch {
            failure = ErrorText.message(for: error)
        }
        if didFinish {
            onStartFailed(failure)
        } else {
            message = failure
        }
    }

    private func showDuplicate(bookId: String?) {
        isDuplicate = true
        duplicateTitle = trimmedTitle
        duplicateBookId = bookId
        message = ErrorText.text(for: .bookDuplicate, on: .bookAdd)
    }

    private func clearRejection() {
        isDuplicate = false
        duplicateBookId = nil
        message = nil
    }
}

extension BookAddModel: CustomStringConvertible {
    nonisolated var description: String { "BookAddModel" }
}
