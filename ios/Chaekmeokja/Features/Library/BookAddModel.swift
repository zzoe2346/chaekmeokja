import APIClient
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
        didSet { clearRejection() }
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

    private let bookAddAPI: any BookAddAPI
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
    init(
        bookAddAPI: any BookAddAPI,
        titleMaxLength: Int?,
        authorMaxLength: Int?,
        onAdded: @escaping @MainActor () -> Void = {},
        onOpenBook: @escaping @MainActor (String) -> Void = { _ in },
        mode: Mode = .add,
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        onStarted: @escaping @MainActor (String) -> Void = { _ in },
        onStartFailed: @escaping @MainActor (String) -> Void = { _ in }
    ) {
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
                author: trimmedAuthor.isEmpty ? nil : trimmedAuthor
            )
            didFinish = true
            // 책은 이미 서재에 들어갔다. 시트를 닫고 서재를 다시 부른 뒤 시작한다.
            onAdded()
            if mode == .addAndStart {
                await start(bookId: book.id)
            }
        } catch BookAddError.duplicate(let existingBookId) {
            showDuplicate(bookId: existingBookId)
        } catch APIError.server(status: 409, code: "BOOK_DUPLICATE", _) {
            showDuplicate(bookId: nil)
        } catch APIError.server(status: 422, _, let serverMessage) where !serverMessage.isEmpty {
            message = serverMessage
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "추가하지 못했어요. 다시 해 주세요"
        }
    }

    /// "책 보기" 링크. 같은 책의 ID를 알 때만 보인다.
    var showsOpenDuplicate: Bool { duplicateBookId != nil }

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
        } catch APIError.network {
            failure = "인터넷에 연결되어 있지 않아요"
        } catch {
            failure = "잠시 뒤에 다시 해 주세요"
        }
        if didFinish {
            onStartFailed(failure)
        } else {
            message = failure
        }
    }

    private func showDuplicate(bookId: String?) {
        isDuplicate = true
        duplicateBookId = bookId
        message = "이미 서재에 있는 책이에요"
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
