import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 추가 시작 모드와 열린 세션 테스트가 쓰는 가짜와 도우미.

enum StartModeFixtures {
    static let newBook = Book(id: "bk_n", title: "[새 책]", author: nil, highlightCount: 0)
    static let duplicateWithBookId = BookAddError.duplicate(existingBookId: "bk_d")
    static let validation = BookAddFixtures.validation

    static let openSession = OpenSession(
        id: "se_o",
        bookId: "bk_1",
        startedAt: LibraryFixtures.date("2026-11-09T01:00:00Z"),
        photoCount: 0
    )

    /// 읽는 책이 있는 서재. `openSession`만 고른다.
    static func library(openSession: OpenSession?) -> Library {
        let base = LibraryFixtures.empty(readingBookTotal: 1)
        return Library(
            pending: base.pending,
            pendingTotal: base.pendingTotal,
            readingBooks: base.readingBooks,
            readingBookTotal: base.readingBookTotal,
            todayReview: base.todayReview,
            recentHighlights: base.recentHighlights,
            finishedBookCount: base.finishedBookCount,
            openSession: openSession
        )
    }

    static func pending(sessionId: String, kind: Library.Pending.Kind) -> Library.Pending {
        Library.Pending(
            sessionId: sessionId,
            kind: kind,
            bookTitle: "[책 제목]",
            endedAt: LibraryFixtures.date("2026-11-08T00:30:00Z"),
            remainingPhotoCount: kind == .review ? 1 : nil,
            suggestionCount: kind == .action ? 3 : nil
        )
    }
}

/// 서재 화면 모델과 책 추가·세션 시작 가짜. 띄우라고 한 세션 화면은 `presented`에 남는다. 캐시는 임시 폴더에 둔다.
@MainActor
struct StartModeLibraryHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let bookAddAPI: FakeBookAddAPI
    let sessionStartAPI: FakeSessionStartAPI
    let presented: SessionPresentRecorder

    init(
        libraryAPI: FakeLibraryAPI = FakeLibraryAPI(.success(LibraryFixtures.empty(readingBookTotal: 0))),
        bookAddAPI: FakeBookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook)),
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_n")),
        directory: URL
    ) {
        let presented = SessionPresentRecorder()
        self.libraryAPI = libraryAPI
        self.bookAddAPI = bookAddAPI
        self.sessionStartAPI = sessionStartAPI
        self.presented = presented
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: bookAddAPI,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) },
            store: DataStore()
        )
    }

    /// 책이 하나도 없는 서재를 불러오고 독서 시작으로 책 추가 시트(시작 모드)를 연다.
    func openStartModeSheet() async -> BookAddModel? {
        await model.onAppear()
        model.startReading()
        return model.bookAdd
    }
}

/// 서재 캐시를 임시 폴더에 둔 `AppModel`과, 세션 화면을 그 `AppModel`로 띄우는 서재 화면 모델.
@MainActor
struct AppSessionLibraryHarness {
    let appModel: AppModel
    let library: LibraryModel
    let libraryAPI: FakeLibraryAPI

    init(libraryAPI: FakeLibraryAPI, defaults: UserDefaults, directory: URL) {
        let app = SignedInLibraryHarness(defaults: defaults, directory: directory)
        let appModel = app.model
        self.appModel = appModel
        self.libraryAPI = libraryAPI
        self.library = LibraryModel(
            libraryAPI: libraryAPI,
            cache: app.cache,
            userID: LibraryFixtures.userA,
            presentSession: { route in appModel.presentSession(route) },
            store: appModel.dataStore
        )
    }
}

/// 관찰한 값이 바뀐 수를 센다(`withObservationTracking`의 `onChange`).
final class ChangeCounter: Sendable {
    private let count = Mutex(0)

    var value: Int {
        count.withLock { $0 }
    }

    func increment() {
        count.withLock { $0 += 1 }
    }
}
