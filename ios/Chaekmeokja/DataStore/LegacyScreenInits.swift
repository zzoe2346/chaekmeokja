import APIClient
import Foundation

// 옛 init. 화면 모델이 API를 바로 받던 모양으로, 머지된 테스트와 미리 보기 가짜가 쓴다.
// 화면 모델마다 제 `DataStore`를 만들어 넣는다(화면끼리 나누지 않는다).
// 화면 파일(`Features/`)에는 API 이름을 두지 않으려고 여기 둔다. SEO-161에서 옛 테스트와 함께 지운다.

extension MySentencesModel {
    convenience init(
        highlightsAPI: any HighlightsAPI,
        booksAPI: any AllBooksAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        searchDelay: Duration = .milliseconds(300)
    ) {
        self.init(
            store: DataStore(highlightsAPI: highlightsAPI), booksAPI: booksAPI, bookId: bookId, now: now,
            timeZone: timeZone, searchDelay: searchDelay)
    }
}

extension BookDetailModel {
    convenience init(
        id: String,
        bookDetailAPI: any BookDetailAPI,
        bookEditAPI: any BookEditAPI = NoBookEditAPI(),
        highlightsAPI: any HighlightsAPI,
        actionsAPI: any ActionsAPI,
        titleMaxLength: Int? = nil,
        authorMaxLength: Int? = nil,
        openRoute: @escaping @MainActor (AppRoute) -> Void,
        onBookChanged: @escaping @MainActor () -> Void = {},
        onDeleted: @escaping @MainActor () -> Void = {},
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        presentSession: @escaping @MainActor (SessionRoute) -> Void = { _ in }
    ) {
        self.init(
            id: id, store: DataStore(highlightsAPI: highlightsAPI), bookDetailAPI: bookDetailAPI,
            bookEditAPI: bookEditAPI, actionsAPI: actionsAPI, titleMaxLength: titleMaxLength,
            authorMaxLength: authorMaxLength, openRoute: openRoute, onBookChanged: onBookChanged,
            onDeleted: onDeleted, now: now, timeZone: timeZone, sessionStartAPI: sessionStartAPI,
            presentSession: presentSession)
    }
}

extension HighlightDetailModel {
    convenience init(
        id: String,
        detailAPI: any HighlightDetailAPI,
        openHighlight: @escaping @MainActor (HighlightRoute) -> Void = { _ in },
        onSelectAction: (@MainActor (String) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        photoLoader: PhotoImageLoader? = nil,
        editAPI: any HighlightEditAPI = NoHighlightEditAPI(),
        editMaxLength: Int? = nil,
        onChange: @escaping @MainActor (HighlightChange) -> Void = { _ in },
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        onDismiss: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            id: id, store: DataStore(highlightDetailAPI: detailAPI, highlightEditAPI: editAPI),
            openHighlight: openHighlight, onSelectAction: onSelectAction, now: now, timeZone: timeZone,
            photoLoader: photoLoader, editMaxLength: editMaxLength, onChange: onChange, photosAPI: photosAPI,
            onDismiss: onDismiss)
    }
}

extension ReviewCardModel {
    convenience init(
        highlightId: String,
        reviewId: String?,
        detailAPI: any HighlightDetailAPI,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        onClose: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            highlightId: highlightId, reviewId: reviewId, store: DataStore(highlightDetailAPI: detailAPI), now: now,
            timeZone: timeZone, onClose: onClose)
    }
}
