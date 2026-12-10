import APIClient
import Foundation

/// 문장. 목록(`GET /highlights`)과 상세(`GET /highlights/{id}`)가 같은 문장을 한 곳에 넣는다.
extension DataStore {
    // MARK: 읽기

    /// 문장 하나(목록 모양). 받은 적 없거나 지웠으면 nil.
    func highlight(id: String) -> Highlight? {
        highlights[id]
    }

    /// 문장 상세. 상세를 받은 적 없거나 지웠으면 nil.
    func highlightDetail(id: String) -> HighlightDetail? {
        guard let highlight = highlights[id], let extras = highlightExtras[id] else { return nil }
        return HighlightDetail(
            id: highlight.id, text: highlight.text, page: highlight.page, savedAt: highlight.savedAt,
            book: highlight.book, photoId: extras.photoId,
            feeling: extras.feeling)
    }

    /// 지운 문장인지. 따로 받은 목록(서재의 최근 문장 등)이 거른다.
    func isHighlightDeleted(id: String) -> Bool {
        deletedHighlightIds.contains(id)
    }

    /// 이 책의 문장 수를 다시 받아야 하는지.
    func isHighlightCountStale(bookId: String) -> Bool {
        staleHighlightCountBookIds.contains(bookId)
    }

    /// 이 책의 문장 수를 새로 받았다.
    func markHighlightCountFresh(bookId: String) {
        staleHighlightCountBookIds.remove(bookId)
    }

    // MARK: 받기

    /// `GET /highlights`. 받은 문장을 넣고 그 쪽을 돌려준다. 화면은 순서(ID)만 갖고 본문은 여기서 읽는다.
    ///
    /// 부른 쪽이 취소하면 요청도 취소한다(검색어가 바뀌면 앞 요청을 끊는다). 끝까지 받아야 하면 부른 쪽이 제 Task에서 부른다.
    /// 이 요청보다 뒤에 시작한 요청이 이미 쓴 문장은 덮지 않는다.
    /// - Throws: `APIError`
    func loadHighlights(
        bookId: String?, query: String?, cursor: String?, limit: Int? = nil
    ) async throws -> HighlightPage {
        let number = nextRequestNumber()
        let page = try await highlightsAPI.list(bookId: bookId, query: query, cursor: cursor, limit: limit)
        for item in page.items where claim(item.id, number: number) {
            guard !deletedHighlightIds.contains(item.id) else { continue }
            // 지운 책의 문장은 늦게 온 목록에 있어도 넣지 않는다.
            if let bookId = item.book?.id, deletedBookIds.contains(bookId) { continue }
            highlights[item.id] = item
        }
        return page
    }

    /// 문장 탭 첫 쪽(모든 책, 검색 없음)을 미리 받아 둔다. 실패하면 두지 않고, 탭을 열 때 받는다.
    /// 받는 동안 로그아웃했으면(`clear()`) 두지 않는다. (위험: 데이터노출)
    func prefetchHighlights() async {
        let cleared = clearedNumber
        guard let page = try? await loadHighlights(bookId: nil, query: nil, cursor: nil) else { return }
        guard cleared == clearedNumber else { return }
        prefetchedHighlightPage = PrefetchedHighlightPage(ids: page.items.map(\.id), nextCursor: page.nextCursor)
    }

    /// `GET /highlights/{id}`. 404면 지운 것으로 빼고 다시 던진다.
    /// - Throws: `APIError`
    func loadHighlight(id: String) async throws -> HighlightDetail {
        let number = nextRequestNumber()
        let api = highlightDetailAPI
        let result = await Task { try await api.detail(id: id) }.result
        switch result {
        case .success(let detail):
            if claim(id, number: number) { put(detail) }
            return highlightDetail(id: id) ?? detail
        case .failure(let error):
            if case APIError.server(status: 404, _, _) = error, claim(id, number: number) {
                remove(id: id)
            }
            throw error
        }
    }

    /// `GET /highlights/{id}/similar`. 한 화면만 쓰는 조회라 넣지 않는다.
    /// - Throws: `APIError`
    func loadSimilarHighlights(id: String) async throws -> [SimilarHighlight] {
        let api = highlightDetailAPI
        return try await Task { try await api.similar(id: id) }.value
    }

    // MARK: 고치기

    /// `PATCH /highlights/{id}`. 응답으로 바로 고친다. 응답 전에 시작한 받기가 늦게 와도 덮지 않는다.
    /// 번호는 응답이 온 뒤에 받는다. 서버가 확정한 값이라, 고치기를 보낸 사이 먼저 온 받기에 밀리지 않는다.
    /// 화면의 `.task`가 취소돼도 보낸 고치기는 끝까지 받는다.
    /// - Throws: `APIError`
    func editHighlight(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        let startNumber = nextRequestNumber()
        let api = highlightEditAPI
        let updated = try await Task { try await api.edit(id: id, text: text, method: method) }.value
        // 고치기를 보낸 뒤 로그아웃했으면 쓰지 않는다.
        guard startNumber > clearedNumber else { return updated }
        if claim(id, number: nextRequestNumber()) { put(updated) }
        return updated
    }

    /// `POST /highlights/{id}/ai-correction`. 제안만 받고 넣지 않는다.
    /// - Throws: `APIError`
    func aiCorrection(id: String) async throws -> AICorrection {
        let api = highlightEditAPI
        return try await Task { try await api.aiCorrection(id: id) }.value
    }

    /// `PUT /highlights/{id}/feeling`. 응답으로 바로 고친다. 통째로 덮어쓰는 저장이라, 같은 문장의 저장이 겹치면
    /// 마지막으로 시작한 저장의 응답만 쓴다(먼저 보낸 저장의 응답이 늦게 와도 덮지 않는다).
    /// 쓸 때의 번호는 `editHighlight`처럼 응답이 온 뒤에 받는다. 저장을 보낸 사이 먼저 온 받기에 밀리지 않는다.
    /// 화면의 `.task`가 취소돼도 보낸 저장은 끝까지 받는다.
    /// - Throws: `APIError`
    func saveHighlightFeeling(
        id: String, rating: Int?, emotions: [FeelingEmotion], memo: String
    ) async throws -> HighlightDetail {
        let startNumber = nextRequestNumber()
        let api = highlightFeelingAPI
        let updated = try await Task {
            try await api.saveFeeling(id: id, rating: rating, emotions: emotions, memo: memo)
        }.value
        // 저장을 보낸 뒤 로그아웃했으면 쓰지 않는다.
        guard startNumber > clearedNumber else { return updated }
        guard claim(Self.feelingSaveKey(id), number: startNumber) else { return updated }
        if claim(id, number: nextRequestNumber()) { put(updated) }
        return updated
    }

    /// 감상 저장끼리의 순서를 적는 키. 문장 키(`id`)와 따로 둔다.
    private static func feelingSaveKey(_ id: String) -> String { "feeling-save:" + id }

    /// 쪽수를 바꿨다(`PATCH /photos/{photoId}`의 응답).
    func updateHighlightPage(id: String, page: Int?) {
        let number = nextRequestNumber()
        highlightPageVersion += 1
        guard claim(id, number: number), var highlight = highlights[id] else { return }
        highlight.page = page
        highlights[id] = highlight
    }

    /// `DELETE /highlights/{id}`. 204·404면 빼고 그 책의 문장 수를 "오래됨"으로 둔다.
    /// 번호는 응답이 온 뒤에 받는다(`editHighlight`와 같은 까닭).
    /// - Throws: 204·404가 아니면 `APIError`
    func deleteHighlight(id: String) async throws {
        let startNumber = nextRequestNumber()
        let api = highlightEditAPI
        let result = await Task { try await api.delete(id: id) }.result
        switch result {
        case .success, .failure(APIError.server(status: 404, _, _)):
            guard startNumber > clearedNumber else { return }
            if claim(id, number: nextRequestNumber()) { remove(id: id) }
        case .failure(let error):
            throw error
        }
    }

    // MARK: 내부

    private func put(_ detail: HighlightDetail) {
        deletedHighlightIds.remove(detail.id)
        // 목록 줄의 감상 요약도 상세의 감상으로 바꾼다. 감상을 고치면 내 문장 목록이 다시 받지 않고 바로 바뀐다.
        highlights[detail.id] = Highlight(
            id: detail.id, text: detail.text, page: detail.page, savedAt: detail.savedAt, book: detail.book,
            feeling: detail.feeling.map { HighlightFeelingBrief(rating: $0.rating, emotions: $0.emotions) },
            feelingNote: detail.feeling.flatMap { $0.memo.isEmpty ? nil : $0.memo })
        highlightExtras[detail.id] = HighlightExtras(
            photoId: detail.photoId, feeling: detail.feeling)
    }

    private func remove(id: String) {
        if let bookId = highlights[id]?.book?.id {
            staleHighlightCountBookIds.insert(bookId)
            highlightCountVersion += 1
        }
        highlights[id] = nil
        highlightExtras[id] = nil
        deletedHighlightIds.insert(id)
    }
}

/// 문장 목록 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoHighlightsAPI: HighlightsAPI {
    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        throw APIError.unexpected(status: 0)
    }
}

/// 고치기 API가 없는 자리(미리 보기, 읽기만 보는 테스트).
struct NoHighlightEditAPI: HighlightEditAPI {
    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        throw APIError.unexpected(status: 0)
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        throw APIError.unexpected(status: 0)
    }

    func delete(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

/// 감상 저장 API가 없는 자리(미리 보기, 읽기만 보는 테스트).
struct NoHighlightFeelingAPI: HighlightFeelingAPI {
    func saveFeeling(id: String, rating: Int?, emotions: [FeelingEmotion], memo: String) async throws -> HighlightDetail
    {
        throw APIError.unexpected(status: 0)
    }
}

/// 문장 상세 API가 없는 자리(미리 보기, 다른 화면만 보는 테스트).
struct NoHighlightDetailAPI: HighlightDetailAPI {
    func detail(id: String) async throws -> HighlightDetail {
        throw APIError.unexpected(status: 0)
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        throw APIError.unexpected(status: 0)
    }
}
