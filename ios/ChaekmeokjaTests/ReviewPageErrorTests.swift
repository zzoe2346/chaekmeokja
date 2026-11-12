import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewPageErrorTests {
    private static let offline = APIError.network(.notConnectedToInternet)
    private static let serverError = APIError.server(
        status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    private func makeHarness(_ photosAPI: PageDeleteFakePhotosAPI) -> ReviewHarness {
        ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                    pollAfterMs: nil
                )),
            photosAPI: photosAPI
        )
    }

    @Test(
        "CAP-06 V9 원본 보기 쪽수 저장 연결 실패 → pageSaveError \"인터넷에 연결되어 있지 않아요\", message nil / 500 → \"잠시 뒤에 다시 해 주세요\", message nil / 그 뒤 성공 → pageSaveError nil, 카드 쪽수 바뀜. 대조군: 성공만 → 둘 다 nil"
    )
    func pageSaveErrorStaysInViewer() async throws {
        let photosAPI = PageDeleteFakePhotosAPI(results: [
            .failure(Self.offline), .failure(Self.serverError), .success(158),
        ])
        let harness = makeHarness(photosAPI)
        await harness.model.onAppear()
        try #require(harness.model.pageText(photoId: "ph_1") == "쪽수 넣기")
        try #require(harness.model.message == nil)

        // 연결 실패
        await harness.model.changePageNumber(photoId: "ph_1", text: "158")
        #expect(photosAPI.callCount == 1)
        #expect(harness.model.pageSaveError == "인터넷에 연결되어 있지 않아요")
        #expect(harness.model.message == nil)

        // 500
        await harness.model.changePageNumber(photoId: "ph_1", text: "158")
        #expect(photosAPI.callCount == 2)
        #expect(harness.model.pageSaveError == "잠시 뒤에 다시 해 주세요")
        #expect(harness.model.message == nil)

        // 그 뒤 성공
        await harness.model.changePageNumber(photoId: "ph_1", text: "158")
        #expect(photosAPI.callCount == 3)
        #expect(harness.model.pageSaveError == nil)
        #expect(harness.model.pageText(photoId: "ph_1") == "158쪽")

        // 대조군: 성공만
        let successAPI = PageDeleteFakePhotosAPI(results: [.success(158)])
        let success = makeHarness(successAPI)
        await success.model.onAppear()
        await success.model.changePageNumber(photoId: "ph_1", text: "158")

        #expect(successAPI.calls == [PageDeletePageCall(photoId: "ph_1", page: 158)])
        #expect(success.model.pageSaveError == nil)
        #expect(success.model.message == nil)
        #expect(success.model.pageText(photoId: "ph_1") == "158쪽")
    }

    @Test(
        "CAP-06 V10 500 실패 뒤 clearPageSaveError() → pageSaveError nil. 대조군: 지우기 전에는 \"잠시 뒤에 다시 해 주세요\" / 원본 보기 구조체 안에 pageSaveError 1번 이상, clearPageSaveError() 1번"
    )
    func clearsPageSaveError() async throws {
        let photosAPI = PageDeleteFakePhotosAPI(results: [.failure(Self.serverError)])
        let harness = makeHarness(photosAPI)
        await harness.model.onAppear()

        await harness.model.changePageNumber(photoId: "ph_1", text: "158")

        // 대조군: 지우기 전
        #expect(harness.model.pageSaveError == "잠시 뒤에 다시 해 주세요")

        harness.model.clearPageSaveError()
        #expect(harness.model.pageSaveError == nil)

        // 원본 보기 화면이 그 오류를 그리고, 열 때 지운다.
        let source = try Self.source("Chaekmeokja/Features/Review/ReviewView.swift")
        let viewer = try #require(
            Self.structBlock(named: "ReviewOriginalViewer", in: source), "원본 보기 구조체를 찾지 못했다")

        #expect(Self.count(of: "pageSaveError", in: viewer) >= 1)
        #expect(Self.count(of: "clearPageSaveError()", in: viewer) == 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 소스 글.
    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let file = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: file, encoding: .utf8)
    }

    /// `struct <name>` 줄부터 맨 앞 칸의 `}`까지. 주석 줄은 뺀다.
    private static func structBlock(named name: String, in source: String) -> String? {
        let lines = source.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.contains("struct \(name)") }) else { return nil }
        var block: [String] = []
        for line in lines[start...] {
            block.append(line)
            if line.hasPrefix("}") { break }
        }
        return
            block
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
