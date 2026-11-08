import APIClient
import Foundation
import Observation

/// 책 추가 시트(S04, `v2-BookAdd`) 화면 모델.
@MainActor
@Observable
final class BookAddModel {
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

    private let bookAddAPI: any BookAddAPI
    private let titleMaxLength: Int?
    private let authorMaxLength: Int?
    private let onAdded: @MainActor () -> Void

    /// - Parameters:
    ///   - titleMaxLength: `GET /app-config`의 `bookTitleMaxLength`. nil이면 앱에서 막지 않고 서버의 422를 보인다.
    ///   - onAdded: 201 뒤 부른다.
    init(
        bookAddAPI: any BookAddAPI,
        titleMaxLength: Int?,
        authorMaxLength: Int?,
        onAdded: @escaping @MainActor () -> Void = {}
    ) {
        self.bookAddAPI = bookAddAPI
        self.titleMaxLength = titleMaxLength
        self.authorMaxLength = authorMaxLength
        self.onAdded = onAdded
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
        } catch APIError.server(status: 409, code: "BOOK_DUPLICATE", _) {
            isDuplicate = true
            message = "이미 서재에 있는 책이에요"
        } catch APIError.server(status: 422, _, let serverMessage) where !serverMessage.isEmpty {
            message = serverMessage
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "추가하지 못했어요. 다시 해 주세요"
        }
    }

    private func clearRejection() {
        isDuplicate = false
        message = nil
    }
}

extension BookAddModel: CustomStringConvertible {
    nonisolated var description: String { "BookAddModel" }
}
