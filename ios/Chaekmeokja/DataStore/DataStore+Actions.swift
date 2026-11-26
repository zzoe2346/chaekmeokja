import APIClient
import Foundation

/// 해보기. 목록(`GET /actions`)과 상세(`GET /actions/{id}`)가 같은 해보기를 한 곳에 넣는다.
///
/// 상태를 바꾸거나 지우거나 되살리면 해보기 목록, 해보기 상세, 책 상세, 문장 상세가 다시 받지 않고 바뀐다(ADR 0038).
/// 해보기 제안(S14 생성 흐름)은 한 화면만 쓰므로 여기 두지 않는다.
extension DataStore {
    // MARK: 읽기

    /// 해보기 하나. 받은 적 없거나 지웠으면 nil.
    func action(id: String) -> Action? {
        actions[id]
    }

    /// 지운 해보기인지.
    func isActionDeleted(id: String) -> Bool {
        deletedActionIds.contains(id)
    }

    // MARK: 받기

    /// `GET /actions`. 받은 해보기를 넣고 그 쪽을 돌려준다. 화면은 순서(ID)만 갖고 값은 여기서 읽는다.
    /// `bookId`로 받은 해보기는 그 책의 것으로 적어 둔다. 책을 지우면 함께 뺀다.
    /// - Throws: `APIError`
    func loadActions(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        let number = nextRequestNumber()
        let api = actionsAPI
        let page = try await Task {
            try await api.list(status: status, bookId: bookId, cursor: cursor, limit: limit)
        }.value
        // 지운 책의 해보기는 늦게 온 목록에 있어도 넣지 않는다.
        if let bookId, deletedBookIds.contains(bookId) { return page }
        for item in page.items where claim(Self.actionKey(item.id), number: number) {
            guard !deletedActionIds.contains(item.id) else { continue }
            actions[item.id] = item
            if let bookId { actionBookIds[item.id] = bookId }
        }
        return page
    }

    /// `GET /actions/{id}`. 404면 지운 것으로 빼고 다시 던진다.
    /// - Throws: `APIError`
    func loadAction(id: String) async throws -> Action {
        let number = nextRequestNumber()
        let api = actionsAPI
        let result = await Task { try await api.actionDetail(id: id) }.result
        switch result {
        case .success(let action):
            if claim(Self.actionKey(id), number: number) { put(action) }
            return actions[id] ?? action
        case .failure(let error):
            if case APIError.server(status: 404, _, _) = error, claim(Self.actionKey(id), number: number) {
                removeAction(id: id)
            }
            throw error
        }
    }

    // MARK: 고치기

    /// `PATCH /actions/{id}`(상태 또는 문구). 응답으로 바로 고친다.
    /// 번호는 응답이 온 뒤에 받는다(`editHighlight`와 같은 까닭). 응답 전에 시작한 받기가 늦게 와도 덮지 않는다.
    /// - Throws: `APIError`. 422
    func updateAction(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        let startNumber = nextRequestNumber()
        let api = actionsAPI
        let updated = try await Task { try await api.update(id: id, content: content, status: status) }.value
        // 보낸 뒤 로그아웃했으면 쓰지 않는다.
        guard startNumber > clearedNumber else { return updated }
        if claim(Self.actionKey(id), number: nextRequestNumber()) { put(updated) }
        return updated
    }

    /// `DELETE /actions/{id}`. 204·404면 뺀다. 번호는 응답이 온 뒤에 받는다.
    /// - Throws: 204가 아니면 `APIError`. 404도 빼고 다시 던진다(화면이 "이미 없음"을 가른다)
    func deleteAction(id: String) async throws {
        let startNumber = nextRequestNumber()
        let api = actionsAPI
        let result = await Task { try await api.deleteAction(id: id) }.result
        switch result {
        case .success:
            guard startNumber > clearedNumber else { return }
            if claim(Self.actionKey(id), number: nextRequestNumber()) { removeAction(id: id) }
        case .failure(let error):
            if case APIError.server(status: 404, _, _) = error, startNumber > clearedNumber,
                claim(Self.actionKey(id), number: nextRequestNumber())
            {
                removeAction(id: id)
            }
            throw error
        }
    }

    /// `POST /actions/{id}/restore`. 응답으로 다시 넣는다. 번호는 응답이 온 뒤에 받는다.
    /// - Throws: `APIError`
    func restoreAction(id: String) async throws -> Action {
        let startNumber = nextRequestNumber()
        let api = actionsAPI
        let restored = try await Task { try await api.restoreAction(id: id) }.value
        guard startNumber > clearedNumber else { return restored }
        if claim(Self.actionKey(id), number: nextRequestNumber()) { put(restored) }
        return restored
    }

    // MARK: 문장 상세

    /// 문장 상세의 해보기 줄에 여기 값을 덮는다. 지운 해보기는 빼고, 받은 해보기는 상태와 문구를 여기서 읽는다.
    func overlayActions(_ items: [HighlightAction]) -> [HighlightAction] {
        items.compactMap { item in
            guard !deletedActionIds.contains(item.id) else { return nil }
            guard let action = actions[item.id] else { return item }
            return HighlightAction(id: item.id, content: action.content, status: action.status.rawValue)
        }
    }

    // MARK: 책 지우기

    /// 책을 지웠다. 그 책으로 받은 해보기와 출처 문장이 그 책의 문장인 해보기를 뺀다.
    /// `removeBook`이 문장을 빼기 전에 부른다(출처 문장으로 책을 알아본다).
    func removeActions(bookId: String) {
        let ids = actions.values.filter { action in
            if actionBookIds[action.id] == bookId { return true }
            return action.sources.contains { source in
                guard let highlightId = source.highlightId else { return false }
                return highlights[highlightId]?.book?.id == bookId
            }
        }.map(\.id)
        for id in ids { removeAction(id: id) }
        // 책을 모르는 해보기(전체 목록으로 받았고 출처 문장도 받지 않음)는 출처의 책 제목으로 맞춘다.
        // 제목이 같은 다른 책일 수 있어 지운 것으로 적지 않고 값만 뺀다. 다음 받기가 서버 값으로 다시 넣는다.
        guard let title = books[bookId]?.title ?? bookDetails[bookId]?.title else { return }
        let unknown = actions.values.filter { action in
            actionBookIds[action.id] == nil
                && action.sources.allSatisfy { source in
                    source.highlightId.flatMap { highlights[$0] } == nil
                }
                && action.sources.contains { $0.bookTitle == title }
        }.map(\.id)
        for id in unknown { actions[id] = nil }
    }

    // MARK: 내부

    /// 늦은 응답 번호의 열쇠. 문장·책 ID와 겹치지 않게 앞에 붙인다.
    private static func actionKey(_ id: String) -> String { "action:\(id)" }

    private func put(_ action: Action) {
        deletedActionIds.remove(action.id)
        actions[action.id] = action
    }

    private func removeAction(id: String) {
        actions[id] = nil
        actionBookIds[id] = nil
        deletedActionIds.insert(id)
    }
}
