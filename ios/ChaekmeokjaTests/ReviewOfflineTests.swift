import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08) 첫 불러오기의 연결 실패를 다른 실패와 같은 오류 상태(LoadFailedState)로 보이는지 본다(SEO-234).
@MainActor
@Suite
struct ReviewOfflineTests {
    @Test(
        "SEO-234 V5 첫 불러오기 연결 실패 → .offline, loadMessage \"되짚어 볼 문장을 불러오지 못했어요\", loadDetail \"인터넷에 연결되어 있지 않아요\", retry()에 200 → .loaded, 두 값 nil. 대조군: 500 → .failed, loadDetail \"잠시 뒤에 다시 해 주세요\""
    )
    func offlineShowsLoadFailedWithDetail() async throws {
        let offlineAPI = FakeReviewAPI(.failure(ReviewFixtures.offline))
        let offline = ReviewHarness(reviewAPI: offlineAPI)

        await offline.model.onAppear()

        #expect(offline.model.loadState == .offline)
        #expect(offline.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(offline.model.loadDetail == "인터넷에 연결되어 있지 않아요")
        #expect(offline.model.photos.isEmpty)

        offlineAPI.script(
            ReviewFixtures.fresh(
                [ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)])],
                pollAfterMs: nil
            ))
        await offline.model.retry()

        #expect(offlineAPI.callCount == 2)
        #expect(offline.model.loadState == .loaded)
        #expect(offline.model.loadMessage == nil)
        #expect(offline.model.loadDetail == nil)
        #expect(offline.model.photos.map(\.photoId) == ["ph_1"])

        // 대조군: 서버 오류
        let failing = ReviewHarness(reviewAPI: FakeReviewAPI(.failure(ReviewFixtures.serverError)))

        await failing.model.onAppear()

        #expect(failing.model.loadState == .failed)
        #expect(failing.model.loadMessage == "되짚어 볼 문장을 불러오지 못했어요")
        #expect(failing.model.loadDetail == "잠시 뒤에 다시 해 주세요")
    }

    @Test(
        "SEO-234 V6 카탈로그에 review.loadOffline 키와 \"연결되면 되짚어 볼 수 있어요\" 값 0개, ReviewView의 .offline 갈래에 LoadFailedState( 1번과 \"wifi.slash\", DSEmptyState( 0번. 대조군: .failed 갈래에 LoadFailedState( 1번, review.loadFailed 값 그대로"
    )
    func offlineBranchUsesLoadFailedState() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["review.loadOffline"] == nil)
        #expect(try MovedCopy.catalogKeys(containing: "연결되면 되짚어 볼 수 있어요").isEmpty)

        let source = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")
        let offline = try Self.caseBranch(".offline", in: source)
        #expect(MovedCopy.standaloneRanges(of: "LoadFailedState(", in: offline).count == 1, "\(offline)")
        #expect(offline.contains("\"wifi.slash\""), "\(offline)")
        #expect(MovedCopy.standaloneRanges(of: "DSEmptyState(", in: offline).isEmpty, "\(offline)")

        // 대조군: 같은 읽기로 실패 갈래를 찾는다.
        let failed = try Self.caseBranch(".failed", in: source)
        #expect(MovedCopy.standaloneRanges(of: "LoadFailedState(", in: failed).count == 1, "\(failed)")
        #expect(catalog.koValues["review.loadFailed"] == ["되짚어 볼 문장을 불러오지 못했어요"])
    }

    // MARK: - 소스 읽기

    /// `model.loadState`로 가르는 `switch`에서 `pattern`이 든 `case` 줄 아래, 그 줄보다 깊이 들여 쓴 줄들.
    private static func caseBranch(_ pattern: String, in source: String) throws -> String {
        let switchRange = try #require(source.range(of: "switch model.loadState"), "switch model.loadState 없음")
        let lines = String(source[switchRange.lowerBound...]).components(separatedBy: "\n")
        let start = try #require(
            lines.firstIndex { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return trimmed.hasPrefix("case ") && trimmed.contains(pattern)
            },
            "\(pattern) 갈래 없음")
        let indent = lines[start].prefix { $0 == " " }.count
        var body: [String] = []
        for line in lines[(start + 1)...] {
            if line.trimmingCharacters(in: .whitespaces).isEmpty { continue }
            if line.prefix(while: { $0 == " " }).count <= indent { break }
            body.append(line)
        }
        return body.joined(separator: "\n")
    }
}
