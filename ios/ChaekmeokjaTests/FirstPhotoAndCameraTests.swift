import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// 첫 독서 팁과 카메라를 못 켤 때의 안내(`2026-11-16-ios-qa13-polish` 17, 22).
/// 값은 화면 모델과 기기 저장(`UserDefaults`)으로, 화면 문구는 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct FirstPhotoAndCameraTests {
    // MARK: - V21 첫 사진 표시

    @Test(
        """
        SES-02 V21 첫 사진 표시 없음 → ReadingModel 팁 보임 true / 사진 1장이 큐에 들어감 → 표시 켜짐, 같은 화면에서 팁 false \
        / 새 ReadingModel(같은 UserDefaults) → false. 대조군: 찍고 "다시 찍기"만 하고 큐에 넣지 않음 → 표시 꺼진 채
        """
    )
    func firstQueuedPhotoHidesTip() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let reading = FirstPhotoReading(directory: directory, defaults: storage.defaults)
        await reading.model.onAppear()

        #expect(FirstPhotoStore(defaults: storage.defaults).hasTakenFirstPhoto == false)
        #expect(reading.model.showsFirstPhotoTip == true)

        // 대조군: 찍고 "다시 찍기"만 하고 닫음 → 큐에 들어가지 않음
        let discarded = try await reading.openedCamera()
        await discarded.shutter(CaptureFixtures.raw)
        try #require(discarded.card == .thumbnail)
        discarded.retake()
        await discarded.close()
        try #require(reading.model.capture == nil)

        #expect(await reading.upload.queue.items().isEmpty)
        #expect(FirstPhotoStore(defaults: storage.defaults).hasTakenFirstPhoto == false)
        #expect(reading.model.showsFirstPhotoTip == true)

        // 사진 1장이 큐에 들어감(확인 카드 "완료")
        let capture = try await reading.openedCamera()
        await capture.shutter(CaptureFixtures.raw)
        try #require(capture.card == .thumbnail)
        await capture.saveAndFinish()

        #expect(await reading.upload.queue.items().count == 1)
        #expect(FirstPhotoStore(defaults: storage.defaults).hasTakenFirstPhoto == true)
        #expect(reading.model.showsFirstPhotoTip == false)

        // 새 ReadingModel, 같은 UserDefaults
        let nextDirectory = UploadQueueDirectory()
        defer { nextDirectory.tearDown() }
        let next = FirstPhotoReading(directory: nextDirectory, defaults: storage.defaults)
        await next.model.onAppear()

        #expect(next.model.showsFirstPhotoTip == false)
    }

    // MARK: - V22 로그아웃과 새 설치

    @Test(
        """
        SES-02 V22 첫 사진 표시가 켜진 기기에서 로그아웃(AppModel.logout()) → 표시 남음, 새 ReadingModel 팁 false \
        / 다른 UserDefaults(새 설치) → 팁 보임
        """
    )
    func firstPhotoMarkSurvivesLogout() async throws {
        let logout = SettingsLogoutHarness()
        defer { logout.tearDown() }
        let defaults = logout.storage.defaults
        await logout.model.start()
        try #require(logout.model.state == .main)
        try #require(logout.configStore.loadUserID() == LibraryFixtures.userA)

        // 같은 기기(같은 UserDefaults)에서 첫 사진을 큐에 넣는다.
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let reading = FirstPhotoReading(directory: directory, defaults: defaults)
        await reading.model.onAppear()
        let capture = try await reading.openedCamera()
        await capture.shutter(CaptureFixtures.raw)
        try #require(capture.card == .thumbnail)
        await capture.saveAndFinish()
        try #require(FirstPhotoStore(defaults: defaults).hasTakenFirstPhoto == true)

        #expect(await logout.model.logout() == .done)
        #expect(logout.model.state == .signIn)
        // 같은 UserDefaults에서 로그아웃이 지우는 값은 지워졌다.
        #expect(logout.configStore.loadUserID() == nil)

        #expect(FirstPhotoStore(defaults: defaults).hasTakenFirstPhoto == true)
        let afterDirectory = UploadQueueDirectory()
        defer { afterDirectory.tearDown() }
        let after = FirstPhotoReading(directory: afterDirectory, defaults: defaults)
        await after.model.onAppear()
        #expect(after.model.showsFirstPhotoTip == false)

        // 새 설치: 다른 UserDefaults
        let fresh = TestDefaults()
        defer { fresh.tearDown() }
        let freshDirectory = UploadQueueDirectory()
        defer { freshDirectory.tearDown() }
        let installed = FirstPhotoReading(directory: freshDirectory, defaults: fresh.defaults)
        await installed.model.onAppear()

        #expect(FirstPhotoStore(defaults: fresh.defaults).hasTakenFirstPhoto == false)
        #expect(installed.model.showsFirstPhotoTip == true)
    }

    // MARK: - V23 팁 문구

    @Test(
        """
        SES-02 V23 ReadingView.swift에 "표시한 쪽을 찍어 두세요" 1번, \
        "끝나면 문장을 뽑아 정리해요" 1번, "책에 집중해 보세요" 1번(그대로). 대조군: 옛 문구 "마음에 든 문장에 표시했다면" 0번
        """
    )
    func readingTipCopy() throws {
        let reading = try Self.sourceWithoutComments(at: Self.readingView)

        #expect(Self.count(of: "\"표시한 쪽을 찍어 두세요\"", in: reading) == 1)
        #expect(Self.count(of: "\"끝나면 문장을 뽑아 정리해요\"", in: reading) == 1)
        #expect(Self.count(of: "\"마음에 든 문장에 표시했다면\"", in: reading) == 0)
        #expect(Self.count(of: "\"책에 집중해 보세요\"", in: reading) == 1)
    }

    // MARK: - V24 카메라 설정 실패

    @Test(
        """
        CAP-01 V24 카메라 설정 실패 → cameraUnavailable, 셔터 꺼짐 / "다시 해 보기" → 설정 1번 더, 성공하면 미리보기 \
        / 다시 해 보기 뒤 또 실패 → cameraUnavailable 그대로, 설정 합 2번, 셔터 꺼짐 / "닫기" → 닫기 1번. \
        대조군: 권한 거절 → denied, 설정 0번
        """
    )
    func cameraSetupFailureShowsUnavailable() async throws {
        // 처음 실패, 다시 해 보기에 성공
        let recoveringDirectory = UploadQueueDirectory()
        defer { recoveringDirectory.tearDown() }
        let recoveringSetup = ScriptedCameraSetup([false, true])
        let recovering = CameraSetupCapture(
            directory: recoveringDirectory, camera: FakeCameraAccess(.authorized), setup: recoveringSetup)

        await recovering.model.onAppear()

        #expect(recoveringSetup.callCount == 1)
        #expect(recovering.model.isCameraUnavailable == true)
        #expect(recovering.model.isPreviewing == false)
        #expect(recovering.model.isDenied == false)
        #expect(recovering.model.isShutterEnabled == false)
        await recovering.model.shutter(CaptureFixtures.raw)
        #expect(recovering.processor.callCount == 0)
        #expect(recovering.model.card == nil)

        await recovering.model.retryCamera()

        #expect(recoveringSetup.callCount == 2)
        #expect(recovering.model.isCameraUnavailable == false)
        #expect(recovering.model.isPreviewing == true)
        #expect(recovering.model.isShutterEnabled == true)

        // 다시 해 보기 뒤에도 실패
        let failingDirectory = UploadQueueDirectory()
        defer { failingDirectory.tearDown() }
        let failingSetup = ScriptedCameraSetup([false, false])
        let failing = CameraSetupCapture(
            directory: failingDirectory, camera: FakeCameraAccess(.authorized), setup: failingSetup)

        await failing.model.onAppear()
        await failing.model.retryCamera()

        #expect(failingSetup.callCount == 2)
        #expect(failing.model.isCameraUnavailable == true)
        #expect(failing.model.isPreviewing == false)
        #expect(failing.model.isShutterEnabled == false)

        // 닫기
        await failing.model.close()

        #expect(failing.recorder.closeCount == 1)

        // 대조군: 권한 거절
        let deniedDirectory = UploadQueueDirectory()
        defer { deniedDirectory.tearDown() }
        let deniedSetup = ScriptedCameraSetup([true])
        let denied = CameraSetupCapture(
            directory: deniedDirectory, camera: FakeCameraAccess(.denied), setup: deniedSetup)

        await denied.model.onAppear()

        #expect(denied.model.isDenied == true)
        #expect(denied.model.isCameraUnavailable == false)
        #expect(denied.model.isPreviewing == false)
        #expect(deniedSetup.callCount == 0)
    }

    // MARK: - V25 카메라를 켤 수 없음 화면 문구

    @Test(
        """
        CAP-01 V25 CaptureView.swift에 "카메라를 켤 수 없어요" 1번, "다시 해 보기" 1번 이상(retryCamera()를 부름), \
        "설정 열기" 1번
        """
    )
    func cameraUnavailableCopy() throws {
        let capture = try Self.sourceWithoutComments(at: Self.captureView)

        #expect(Self.count(of: "\"카메라를 켤 수 없어요\"", in: capture) == 1)
        #expect(Self.count(of: "\"다시 해 보기\"", in: capture) >= 1)
        #expect(Self.count(of: "retryCamera()", in: capture) >= 1)
        #expect(Self.count(of: "\"설정 열기\"", in: capture) == 1)
    }

    // MARK: - CAP-10 위 닫기는 늘 X

    @Test(
        """
        CAP-10 V11 CaptureView.swift 위 막대에 xmark 닫기 버튼(접근성 "닫기")이 늘 있고 "완료" 글자 버튼 0번, \
        CaptureModel.swift에 savedHere 0번. 대조군: 확인 카드의 "완료"(Text) 1번 그대로
        """
    )
    func topCloseIsAlwaysX() throws {
        let capture = try Self.sourceWithoutComments(at: Self.captureView)
        let model = try Self.sourceWithoutComments(at: Self.captureModel)

        #expect(Self.count(of: "Button(\"완료\")", in: capture) == 0)
        #expect(Self.count(of: "savedHere", in: capture) == 0)
        #expect(Self.count(of: "savedHere", in: model) == 0)
        #expect(Self.count(of: ".accessibilityLabel(\"닫기\")", in: capture) >= 1)
        #expect(Self.count(of: "Text(\"완료\")", in: capture) == 1)
    }

    // MARK: - 소스 읽기

    private static let readingView = "Chaekmeokja/Features/Reading/ReadingView.swift"
    private static let captureView = "Chaekmeokja/Features/Capture/CaptureView.swift"
    private static let captureModel = "Chaekmeokja/Features/Capture/CaptureModel.swift"

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        let text = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}

// MARK: - 도우미

/// 카메라 설정(입력·출력 붙이기) 가짜. 넣은 결과를 차례로 준다(하나 남으면 계속). 불린 횟수를 센다.
private final class ScriptedCameraSetup: CameraSetup, Sendable {
    private struct State {
        var results: [Bool]
        var callCount = 0
    }

    private let state: Mutex<State>

    init(_ results: [Bool]) {
        self.state = Mutex(State(results: results))
    }

    /// `configure()`가 불린 횟수.
    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func configure() async -> Bool {
        state.withLock { state in
            state.callCount += 1
            if state.results.count > 1 { return state.results.removeFirst() }
            return state.results.first ?? true
        }
    }
}

/// 카메라 설정 가짜를 붙인 `CaptureModel`(보통 모드) 하나. 큐는 임시 폴더에 둔다.
@MainActor
private struct CameraSetupCapture {
    let model: CaptureModel
    let processor: ScriptedPhotoProcessor
    let recorder: CaptureRecorder

    init(directory: UploadQueueDirectory, camera: FakeCameraAccess, setup: ScriptedCameraSetup) {
        let processor = ScriptedPhotoProcessor(scores: [0.8])
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let upload = UploadQueueHarness(directory: directory)
        let config = CaptureFixtures.config()
        self.processor = processor
        self.recorder = recorder
        self.model = CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            camera: camera,
            cameraSetup: setup,
            processor: processor,
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: upload.queue,
            config: { config },
            photoCount: { 0 },
            now: { clock.now },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: { recorder.confirmed() },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() }
        )
    }
}

/// 첫 사진 표시를 `defaults`에 두는 `ReadingModel`(S05) 하나와 카메라 가짜. 큐는 임시 폴더에 둔다.
@MainActor
private struct FirstPhotoReading {
    let model: ReadingModel
    let upload: UploadQueueHarness

    init(directory: UploadQueueDirectory, defaults: UserDefaults) {
        let sessionAPI = FakeSessionReadingAPI(
            session: [.success(ReadingFixtures.session(status: .open, photoCount: 0))])
        let bookDetailAPI = FakeBookDetailAPI(
            .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)))
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let exits = ReadingExitRecorder()
        let upload = UploadQueueHarness(directory: directory)
        let config = CaptureFixtures.config()
        self.upload = upload
        self.model = ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: sessionAPI,
            bookDetailAPI: bookDetailAPI,
            uploadQueue: upload.queue,
            now: { clock.now },
            onRoute: { route in exits.route(route) },
            onNotFound: { exits.notFound() },
            camera: FakeCameraAccess(.authorized),
            processor: ScriptedPhotoProcessor(scores: [0.8]),
            photoLibrary: CountingPhotoLibrary(),
            config: { config },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            firstPhotoStore: FirstPhotoStore(defaults: defaults)
        )
    }

    /// 카메라를 열고 권한을 확인한 S06. 열리지 않으면 던진다.
    func openedCamera() async throws -> CaptureModel {
        model.openCamera()
        let capture = try #require(model.capture)
        await capture.onAppear()
        return capture
    }
}
