import Foundation
import Testing

@testable import Chaekmeokja

/// S06 위 띠의 책 제목과 사진 수(QA2-19).
@MainActor
@Suite
struct CaptureHeaderTests {
    @Test("QA2-19 S05에서 연 카메라 → 위 띠에 그 책 제목, \"이번 독서 사진 N장\"(S05 사진 수)")
    func readingCameraShowsBookTitleAndPhotoCount() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ReadingCaptureHarness(directory: directory, serverPhotoCount: 2)
        await harness.model.onAppear()

        let capture = try await harness.openedCamera()

        #expect(capture.bookTitle == ReadingFixtures.bookTitle)
        #expect(capture.headerDetail == "이번 독서 사진 2장")
    }

    @Test("QA2-19 보통 모드 사진 수 0 → \"이번 독서 사진 0장\", 책 제목 없음(nil)")
    func normalModeWithoutTitle() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = CaptureHarness(directory: directory, photoCount: 0)

        #expect(harness.model.bookTitle == nil)
        #expect(harness.model.headerDetail == "이번 독서 사진 0장")
    }
}
