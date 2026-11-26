import APIClient
import Foundation
import UIKit

// 옛 init. 화면 모델이 API를 바로 받던 모양으로, 머지된 테스트와 미리 보기 가짜가 쓴다.
// API만 받는 init은 화면 모델마다 제 `DataStore`를 만들어 넣고, store와 API를 함께 받는 init은 받은 API를 그 store에 넣는다.
// 화면 파일(`Features/`)에는 API 이름을 두지 않으려고 여기 둔다. 이 init을 쓰는 머지된 테스트가 남아 있어 지우지 않는다.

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
            store: DataStore(highlightsAPI: highlightsAPI, allBooksAPI: booksAPI), bookId: bookId, now: now,
            timeZone: timeZone, searchDelay: searchDelay)
    }

    /// SEO-157 모양(store와 책 API를 함께 받음). 받은 책 API를 store에 넣는다.
    convenience init(
        store: DataStore,
        booksAPI: any AllBooksAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        searchDelay: Duration = .milliseconds(300)
    ) {
        store.allBooksAPI = booksAPI
        self.init(store: store, bookId: bookId, now: now, timeZone: timeZone, searchDelay: searchDelay)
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
            id: id,
            store: DataStore(
                highlightsAPI: highlightsAPI, bookDetailAPI: bookDetailAPI, bookEditAPI: bookEditAPI,
                actionsAPI: actionsAPI),
            titleMaxLength: titleMaxLength, authorMaxLength: authorMaxLength,
            openRoute: openRoute, onBookChanged: onBookChanged, onDeleted: onDeleted, now: now, timeZone: timeZone,
            sessionStartAPI: sessionStartAPI, presentSession: presentSession)
    }

    /// SEO-157 모양(store와 책 API를 함께 받음). 받은 책 API를 store에 넣는다.
    convenience init(
        id: String,
        store: DataStore,
        bookDetailAPI: any BookDetailAPI,
        bookEditAPI: (any BookEditAPI)? = nil,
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
        store.bookDetailAPI = bookDetailAPI
        if let bookEditAPI { store.bookEditAPI = bookEditAPI }
        self.init(
            id: id, store: store, actionsAPI: actionsAPI, titleMaxLength: titleMaxLength,
            authorMaxLength: authorMaxLength, openRoute: openRoute, onBookChanged: onBookChanged,
            onDeleted: onDeleted, now: now, timeZone: timeZone, sessionStartAPI: sessionStartAPI,
            presentSession: presentSession)
    }
}

extension BookDetailModel {
    /// SEO-158 모양(store와 해보기 API를 함께 받음). 받은 해보기 API를 store에 넣는다.
    convenience init(
        id: String,
        store: DataStore,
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
        store.actionsAPI = actionsAPI
        self.init(
            id: id, store: store, titleMaxLength: titleMaxLength, authorMaxLength: authorMaxLength,
            openRoute: openRoute, onBookChanged: onBookChanged, onDeleted: onDeleted, now: now, timeZone: timeZone,
            sessionStartAPI: sessionStartAPI, presentSession: presentSession)
    }
}

extension ActionListModel {
    convenience init(
        actionsAPI: any ActionsAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        clock: any Clock<Duration> = ContinuousClock(),
        isVoiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }
    ) {
        self.init(
            store: DataStore(actionsAPI: actionsAPI), bookId: bookId, now: now, timeZone: timeZone, clock: clock,
            isVoiceOverRunning: isVoiceOverRunning)
    }
}

extension ActionDetailModel {
    convenience init(
        id: String,
        actionsAPI: any ActionsAPI,
        contentMaxLength: Int?,
        openRoute: @escaping @MainActor (AppRoute) -> Void,
        onDeleted: @escaping @MainActor (String) -> Void,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.init(
            id: id, store: DataStore(actionsAPI: actionsAPI), contentMaxLength: contentMaxLength,
            openRoute: openRoute, onDeleted: onDeleted, now: now, timeZone: timeZone)
    }
}

extension LibraryModel {
    convenience init(
        libraryAPI: any LibraryAPI,
        cache: LibraryCache,
        userID: String,
        isSignedIn: @escaping @MainActor () -> Bool = { true },
        booksAPI: any BooksAPI,
        bookAddAPI: any BookAddAPI = NoBookAddAPI(),
        bookTitleMaxLength: Int? = nil,
        bookAuthorMaxLength: Int? = nil,
        openReviewCard: @escaping @MainActor (String, String?) -> Void = { _, _ in },
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        presentSession: @escaping @MainActor (SessionRoute) -> Void = { _ in },
        isCovered: @escaping @MainActor () -> Bool = { false },
        guideStore: GuideStore = GuideStore(defaults: .standard),
        store: DataStore? = nil
    ) {
        let store = store ?? DataStore()
        store.booksAPI = booksAPI
        self.init(
            libraryAPI: libraryAPI, cache: cache, userID: userID, isSignedIn: isSignedIn, bookAddAPI: bookAddAPI,
            bookTitleMaxLength: bookTitleMaxLength, bookAuthorMaxLength: bookAuthorMaxLength,
            openReviewCard: openReviewCard, sessionStartAPI: sessionStartAPI, presentSession: presentSession,
            isCovered: isCovered, guideStore: guideStore, store: store)
    }
}

extension BookPickerModel {
    convenience init(
        booksAPI: any BooksAPI,
        sessionStartAPI: any SessionStartAPI,
        finishedBookCount: Int,
        onStarted: @escaping @MainActor (String) -> Void = { _ in },
        onAddBook: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            store: DataStore(booksAPI: booksAPI), sessionStartAPI: sessionStartAPI,
            finishedBookCount: finishedBookCount, onStarted: onStarted, onAddBook: onAddBook)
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

extension ReadingModel {
    convenience init(
        sessionId: String,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        uploadQueue: UploadQueue?,
        now: @escaping @MainActor () -> Date = { Date() },
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        onNotFound: @escaping @MainActor () -> Void,
        camera: any CameraAccess = SystemCameraAccess(),
        processor: any PhotoProcessing = PhotoProcessor(detector: VisionDocumentDetector()),
        photoLibrary: any PhotoLibrarySaving = NoPhotoLibrary(),
        config: @escaping @MainActor () -> AppConfig? = { nil },
        openURL: @escaping @MainActor (URL) -> Void = { _ in },
        triggerUploads: @escaping @MainActor () -> Void = {},
        firstPhotoStore: FirstPhotoStore = FirstPhotoStore(defaults: .standard)
    ) {
        self.init(
            sessionId: sessionId, sessionAPI: sessionAPI, store: DataStore(bookDetailAPI: bookDetailAPI),
            uploadQueue: uploadQueue, now: now, onRoute: onRoute, onNotFound: onNotFound, camera: camera,
            processor: processor, photoLibrary: photoLibrary, config: config, openURL: openURL,
            triggerUploads: triggerUploads, firstPhotoStore: firstPhotoStore)
    }
}

extension SummaryModel {
    convenience init(
        sessionId: String,
        summaryAPI: any SessionSummaryAPI,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        onClose: @escaping @MainActor (_ notice: String?) -> Void,
        meAPI: any MeAPI = NoMeAPI(),
        settingsAPI: any SettingsAPI = NoSettingsAPI(),
        notificationAuthorizer: any NotificationAuthorizing = NoNotificationAuthorizer(),
        registerPush: @escaping @MainActor () -> Void = {},
        config: @escaping @MainActor () -> AppConfig? = { nil }
    ) {
        self.init(
            sessionId: sessionId, summaryAPI: summaryAPI, sessionAPI: sessionAPI,
            store: DataStore(bookDetailAPI: bookDetailAPI), onClose: onClose, meAPI: meAPI, settingsAPI: settingsAPI,
            notificationAuthorizer: notificationAuthorizer, registerPush: registerPush, config: config)
    }
}
