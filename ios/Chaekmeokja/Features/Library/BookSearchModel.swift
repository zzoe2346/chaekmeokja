import APIClient
import Foundation
import Observation

/// 책 찾기(카카오 책 검색). 책 추가와 책 고치기가 같이 쓴다.
/// 검색 버튼(또는 키보드 검색)을 눌렀을 때만 부른다. 찾는 중이거나 방금 찾은 말이면 다시 부르지 않는다.
@MainActor
@Observable
final class BookSearchModel {
    /// 찾은 책. 고르거나 말을 바꿔 다시 찾기 전까지 남는다.
    private(set) var results: [FoundBook] = []
    /// 찾는 중. 버튼 옆 돌림표와 버튼 끄기에 쓴다.
    private(set) var isSearching = false
    /// 찾았는데 한 권도 없음. "찾은 책이 없어요"를 보인다.
    private(set) var isEmpty = false

    /// 마지막으로 결과를 받은 말. 같은 말을 다시 누르면 부르지 않는다.
    private var searchedQuery: String?
    private let api: any BookSearchAPI

    init(api: any BookSearchAPI) {
        self.api = api
    }

    /// 이 말로 찾을 수 있는지. 빈 말이거나 찾는 중이면 버튼을 끈다.
    func canSearch(_ query: String) -> Bool {
        !isSearching && !Self.trimmed(query).isEmpty
    }

    /// 찾는다. 실패(503 등)하면 결과를 비우고 직접 입력을 그대로 둔다.
    func search(_ query: String) async {
        let query = Self.trimmed(query)
        guard canSearch(query), query != searchedQuery else { return }
        isSearching = true
        defer { isSearching = false }
        do {
            let found = try await api.searchBooks(query: query)
            results = found
            isEmpty = found.isEmpty
            searchedQuery = query
        } catch {
            results = []
            isEmpty = false
            searchedQuery = nil
        }
    }

    /// 고른 뒤 목록을 닫는다. 같은 말을 다시 누르면 다시 찾는다.
    func clear() {
        results = []
        isEmpty = false
        searchedQuery = nil
    }

    private static func trimmed(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension BookSearchModel: CustomStringConvertible {
    nonisolated var description: String { "BookSearchModel" }
}
