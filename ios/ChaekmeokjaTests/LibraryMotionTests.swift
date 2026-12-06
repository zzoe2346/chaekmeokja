import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재(S04)의 펼치기·접기가 바뀔 때마다 한 번 움직이는지(SEO-212).
@Suite
@MainActor
struct LibraryMotionTests {
    @Test("이어서 하기 3개 중 2줄 → \"1개 더 보기\" 누름 → 3줄, 움직임 1번")
    func expandPendingMovesOnce() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), directory: directory.url)
        await harness.model.onAppear()
        try #require(harness.model.visiblePending.count == 2)

        let motions = MotionCounter()
        DSMotion.$performObserver.withValue(motions.observer) {
            harness.model.expandPending()
        }

        #expect(harness.model.visiblePending.count == 3)
        #expect(motions.count == 1)
    }

}
