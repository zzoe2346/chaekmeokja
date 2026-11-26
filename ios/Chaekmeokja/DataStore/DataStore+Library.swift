import APIClient
import Foundation

/// 서재(`GET /library`)가 받은 책과 문장. 서재 화면 모델은 ID와 서재에만 있는 칸(이어서 하기, 수)만 갖고 값은 여기서 읽는다.
///
/// 서재 응답의 줄은 목록(`GET /books`, `GET /highlights`)과 모양이 달라(저장 시각, 책 ID가 없다) 따로 둔다.
/// 읽을 때 책 상세·문장 상세에서 고친 값을 덧씌우고, 지운 것은 뺀다(ADR 0038).
///
/// 연결이 없을 때는 기기 파일(`LibraryCache`)의 마지막 응답으로 채운다. 파일 값은 가장 오래된 요청으로 보아,
/// 서버 응답을 이미 넣었으면 쓰지 않고 뒤에 온 서버 응답이 늘 덮는다.
extension DataStore {
    // MARK: 읽기

    /// 서재로 받은 읽는 책. 지운 책이면 nil, 책 상세에서 고친 제목이 있으면 그 제목.
    func libraryBook(id: String) -> Library.ReadingBook? {
        guard !deletedBookIds.contains(id), var book = libraryBooks[id] else { return nil }
        if let stored = books[id] { book.title = stored.title }
        return book
    }

    /// 서재로 받은 최근 문장. 지운 문장이면 nil, 문장 상세에서 고친 본문과 쪽수가 있으면 그것.
    func libraryHighlight(id: String) -> Library.RecentHighlight? {
        guard !deletedHighlightIds.contains(id), var recent = libraryHighlights[id] else { return nil }
        if let stored = highlights[id] {
            recent.text = stored.text
            recent.page = stored.page
        }
        return recent
    }

    /// 서재로 받은 오늘의 문장. 문장 상세에서 고친 본문이 있으면 그 본문.
    func libraryTodayHighlight(id: String) -> Library.ReviewHighlight? {
        guard var highlight = libraryTodayHighlights[id] else { return nil }
        if let stored = highlights[id] { highlight.text = stored.text }
        return highlight
    }

    /// 서재 줄이 하나라도 있는지.
    var hasLibrary: Bool {
        !libraryBooks.isEmpty || !libraryHighlights.isEmpty || !libraryTodayHighlights.isEmpty
    }

    // MARK: 넣기

    /// 서버 응답. 서재 줄을 통째로 바꾼다. `number`는 요청을 시작할 때 받은 번호다.
    /// 로그아웃 전에 시작했거나 더 뒤에 시작한 요청이 이미 썼으면 쓰지 않는다.
    func putLibrary(_ library: Library, number: Int) {
        guard claim(Self.libraryKey, number: number) else { return }
        replaceLibrary(with: library)
    }

    /// 기기 파일의 마지막 응답. 서버 응답을 이미 넣었으면 아무것도 하지 않고, 빈 자리만 채운다.
    func fillLibraryFromCache(_ library: Library) {
        guard writtenNumbers[Self.libraryKey] == nil else { return }
        for book in library.readingBooks where libraryBooks[book.id] == nil {
            libraryBooks[book.id] = book
        }
        for recent in library.recentHighlights where libraryHighlights[recent.id] == nil {
            libraryHighlights[recent.id] = recent
        }
        if let today = library.todayReview?.highlight, libraryTodayHighlights[today.id] == nil {
            libraryTodayHighlights[today.id] = today
        }
    }

    // MARK: 내부

    /// 늦은 응답 번호의 열쇠. 서재 응답은 한 번에 한 벌이라 열쇠도 하나다.
    private static let libraryKey = "library"

    private func replaceLibrary(with library: Library) {
        libraryBooks = Dictionary(library.readingBooks.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        libraryHighlights = Dictionary(
            library.recentHighlights.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        libraryTodayHighlights = library.todayReview.map { [$0.highlight.id: $0.highlight] } ?? [:]
    }
}
