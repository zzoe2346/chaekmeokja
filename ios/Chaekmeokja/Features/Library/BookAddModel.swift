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

    /// - Parameters:
    ///   - titleMaxLength: `GET /app-config`의 `bookTitleMaxLength`. nil이면 앱에서 막지 않고 서버의 422를 보인다.
    ///   - onAdded: 201 뒤 부른다.
    ///   - onOpenBook: 같은 책 안내의 "책 보기". 부르는 쪽이 시트를 닫고 그 책 상세(S15)를 연다.
    init(
        bookAddAPI: any BookAddAPI,
        titleMaxLength: Int?,
        authorMaxLength: Int?,
        onAdded: @escaping @MainActor () -> Void = {},
        onOpenBook: @escaping @MainActor (String) -> Void = { _ in },
        mode: Mode = .add
    ) {
        self.mode = mode
        self.bookAddAPI = bookAddAPI
        self.titleMaxLength = titleMaxLength
        self.authorMaxLength = authorMaxLength
        self.onAdded = onAdded
        self.onOpenBook = onOpenBook
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedAuthor: String { author.trimmingCharacters(in: .whitespacesAndNewlines) }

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
            _ = try await bookAddAPI.addBook(title: trimmedTitle, author: trimmedAuthor.isEmpty ? nil : trimmedAuthor)
            didFinish = true
            onAdded()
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
