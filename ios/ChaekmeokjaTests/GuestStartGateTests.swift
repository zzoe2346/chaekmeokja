import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 게스트는 서버에 세션을 열기 전에 로그인·약관을 받는다. 시트를 닫아도 열린 세션이 남지 않고,
/// 앱을 켤 때 열린 세션으로 저절로 가며 시트를 띄우지 않는다.
@Suite
@MainActor
struct GuestStartGateTests {
    @Test(
        "게스트가 이 책으로 독서 시작 → 세션을 열지 않고 미룸, 동의 뒤 미룬 일을 부르면 bk_1로 세션과 독서 중 화면. 대조군: 동의한 사용자는 바로 연다"
    )
    func heroStartWaitsForAgreement() async {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let gate = AgreementGate(isGuest: true)
        let harness = GateHarness(gate: gate, library: Self.library(openSession: nil), directory: directory.url)
        await harness.model.onAppear()

        await harness.model.startHeroBook()
        #expect(harness.sessionStartAPI.bookIds == [])
        #expect(harness.presented.routes == [])
        #expect(gate.deferred.count == 1)

        gate.agree()
        await BookPickerWaiting.until { !harness.presented.routes.isEmpty }
        #expect(harness.sessionStartAPI.bookIds == ["bk_1"])
        #expect(harness.presented.routes == [.reading(sessionId: "se_new")])

        // 대조군
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let signedIn = AgreementGate(isGuest: false)
        let control = GateHarness(
            gate: signedIn, library: Self.library(openSession: nil), directory: controlDirectory.url)
        await control.model.onAppear()
        await control.model.startHeroBook()
        #expect(control.sessionStartAPI.bookIds == ["bk_1"])
        #expect(signedIn.deferred.isEmpty)
    }

    @Test("게스트가 독서 시작(책 고르기) → 책 고르기를 열지 않고 미룸, 동의 뒤 열림. 대조군: 동의한 사용자는 바로 열림")
    func pickerWaitsForAgreement() async {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let gate = AgreementGate(isGuest: true)
        let harness = GateHarness(gate: gate, library: Self.library(openSession: nil), directory: directory.url)
        await harness.model.onAppear()

        harness.model.startReading()
        #expect(harness.model.bookPicker == nil)

        gate.agree()
        #expect(harness.model.bookPicker != nil)

        // 대조군
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = GateHarness(
            gate: AgreementGate(isGuest: false), library: Self.library(openSession: nil),
            directory: controlDirectory.url)
        await control.model.onAppear()
        control.model.startReading()
        #expect(control.model.bookPicker != nil)
    }

    @Test("게스트 서재에 열린 세션 se_open → 독서 중 화면으로 저절로 가지 않음, 시트도 안 띄움. 대조군: 동의한 사용자는 se_open으로 감")
    func openSessionDoesNotResumeForGuest() async {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let gate = AgreementGate(isGuest: true)
        let harness = GateHarness(gate: gate, library: Self.library(openSession: "se_open"), directory: directory.url)
        await harness.model.onAppear()
        #expect(harness.presented.routes == [])
        #expect(gate.deferred.isEmpty)

        // 대조군
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = GateHarness(
            gate: AgreementGate(isGuest: false), library: Self.library(openSession: "se_open"),
            directory: controlDirectory.url)
        await control.model.onAppear()
        #expect(control.presented.routes == [.reading(sessionId: "se_open")])
    }

    private static func library(openSession: String?) -> Library {
        var library = BookListFixtures.library(
            readingBooks: BookListFixtures.books(from: 1, count: 2), readingBookTotal: 2)
        library.openSession = openSession.map {
            OpenSession(id: $0, bookId: "bk_1", startedAt: BookPickerFixtures.startedAt, photoCount: 0)
        }
        return library
    }
}

/// 앱의 `requireAgreementBeforeCapture`처럼: 게스트면 일을 미루고 false, 동의하면 미룬 일을 부른다.
@MainActor
final class AgreementGate {
    private(set) var isGuest: Bool
    private(set) var deferred: [@MainActor () -> Void] = []

    init(isGuest: Bool) {
        self.isGuest = isGuest
    }

    func require(then action: @escaping @MainActor () -> Void) -> Bool {
        guard isGuest else { return true }
        deferred.append(action)
        return false
    }

    func agree() {
        isGuest = false
        let actions = deferred
        deferred = []
        for action in actions { action() }
    }
}

@MainActor
private struct GateHarness {
    let model: LibraryModel
    let sessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_new"))
    let presented = SessionPresentRecorder()

    init(gate: AgreementGate, library: Library, directory: URL) {
        let presented = presented
        model = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(library)),
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) },
            beforeCapture: { gate.require(then: $0) },
            needsAgreement: { gate.isGuest },
            store: DataStore(booksAPI: FakeBookListAPI())
        )
    }
}
