import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세 "내 감상"의 한 줄 감상(SEO-207): 쓰지 않아도 되고, 길이 상한은 `/app-config` 값을 따른다.
@Suite
@MainActor
struct HighlightFeelingMemoTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "SEO-207 V15 상한 10 → 11자 입력은 앞 10자, \"10 / 10\", PUT 0번 / 👍🏻 6개(코드 포인트 12) → 5개. 대조군: 상한 500 → 501자는 500자, 상한 없음 → 600자 그대로, 글자 수 nil"
    )
    func memoFollowsConfiguredLimit() async throws {
        let small = HighlightFeelingHarness(
            server: FeelingFakeHighlightServer(Fixtures.detail()), feelingMemoMaxLength: 10)
        await small.model.onAppear()
        #expect(small.model.feelingMemoCounterText == "0 / 10")

        small.model.setFeelingMemo("가나다라마바사아자차카")

        #expect(small.model.feelingMemo == "가나다라마바사아자차")
        #expect(small.model.feelingMemoCounterText == "10 / 10")
        // 입력만으로는 보내지 않는다.
        #expect(small.server.callCount(.feeling) == 0)

        // 서버처럼 코드 포인트로 센다. 👍🏻는 한 글자지만 코드 포인트 2개다.
        small.model.setFeelingMemo("가나다라마바사아👍🏻")
        #expect(small.model.feelingMemo == "가나다라마바사아👍🏻")
        #expect(small.model.feelingMemoCounterText == "10 / 10")
        small.model.setFeelingMemo("👍🏻👍🏻👍🏻👍🏻👍🏻👍🏻")
        #expect(small.model.feelingMemo == "👍🏻👍🏻👍🏻👍🏻👍🏻")
        #expect(small.model.feelingMemoCounterText == "10 / 10")
        small.model.setFeelingMemo("다시 읽기")
        #expect(small.model.feelingMemoCounterText == "5 / 10")
        #expect(small.server.callCount(.feeling) == 0)

        // 대조군: 서버 기본 500.
        let server = HighlightFeelingHarness(
            server: FeelingFakeHighlightServer(Fixtures.detail()), feelingMemoMaxLength: 500)
        await server.model.onAppear()

        server.model.setFeelingMemo(String(repeating: "가", count: 501))

        #expect(server.model.feelingMemo.unicodeScalars.count == 500)
        #expect(server.model.feelingMemoCounterText == "500 / 500")
        server.model.setFeelingMemo(String(repeating: "가", count: 11))
        #expect(server.model.feelingMemo.unicodeScalars.count == 11)
        #expect(server.model.feelingMemoCounterText == "11 / 500")

        // 대조군: 상한을 받지 못했으면 막지 않는다(서버 422를 보인다).
        let unknown = HighlightFeelingHarness(
            server: FeelingFakeHighlightServer(Fixtures.detail()), feelingMemoMaxLength: nil)
        await unknown.model.onAppear()

        unknown.model.setFeelingMemo(String(repeating: "가", count: 600))

        #expect(unknown.model.feelingMemo.unicodeScalars.count == 600)
        #expect(unknown.model.feelingMemoCounterText == nil)
    }

    @Test(
        "SEO-207 V16 한 줄 감상 입력 뒤 입력을 마침 → PUT 1번 (nil, [], 쓴 글). 바꾸지 않고 다시 마침 → 그대로 1번. 대조군: 안 쓰고 마침 → PUT 0번 / 상한 10이면 자른 글을 보냄"
    )
    func saveMemoWhenEditingEnds() async throws {
        let harness = HighlightFeelingHarness(server: FeelingFakeHighlightServer(Fixtures.detail()))
        await harness.model.onAppear()
        let model = harness.model

        // 대조군: 쓰지 않아도 된다. 바뀐 것이 없으면 보내지 않는다.
        await model.saveFeelingMemo()
        #expect(harness.server.callCount(.feeling) == 0)

        model.setFeelingMemo("다시 읽고 싶다")
        #expect(harness.server.callCount(.feeling) == 0)
        await model.saveFeelingMemo()

        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_1", rating: nil, emotions: [], memo: "다시 읽고 싶다")])
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.memo == "다시 읽고 싶다")
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == nil)

        await model.saveFeelingMemo()
        #expect(harness.server.callCount(.feeling) == 1)

        // 상한 10: 자른 글이 그대로 저장된다.
        let small = HighlightFeelingHarness(
            server: FeelingFakeHighlightServer(Fixtures.detail()), feelingMemoMaxLength: 10)
        await small.model.onAppear()
        small.model.setFeelingMemo("가나다라마바사아자차카")
        await small.model.saveFeelingMemo()

        #expect(small.server.feelingCalls == [FeelingCall(id: "hl_1", rating: nil, emotions: [], memo: "가나다라마바사아자차")])
    }

    @Test(
        "SEO-207 V17 한 줄 감상을 지움 → 빈 감상도 저장(PUT memo \"\"), 울림 3·감정 위로는 그대로 서버에 남음. 대조군: 다시 열면 3·[comfort]·\"\""
    )
    func memoCanBeCleared() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(feeling: Fixtures.feeling(rating: 3, emotions: [.comfort], memo: "처음 감상")))
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        #expect(harness.model.feelingMemo == "처음 감상")

        harness.model.setFeelingMemo("")
        await harness.model.saveFeelingMemo()

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 3, emotions: [.comfort], memo: "")])
        #expect(server.serverFeeling(id: "hl_1")?.memo == "")
        #expect(server.serverFeeling(id: "hl_1")?.rating == 3)

        let fresh = harness.openFresh()
        await fresh.onAppear()
        #expect(fresh.feelingRating == 3)
        #expect(fresh.feelingEmotions == [.comfort])
        #expect(fresh.feelingMemo == "")
    }

    @Test(
        "SEO-207 V18 /app-config의 feelingMemoMaxLength 10 → 새 AppConfigStore 인스턴스가 10을 읽음. 대조군: 칸 없이 저장한 설정 → nil"
    )
    func storesFeelingMemoMaxLength() throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let config = AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            feelingMemoMaxLength: 10
        )

        AppConfigStore(defaults: storage.defaults).saveConfig(config)

        let loaded = try #require(AppConfigStore(defaults: storage.defaults).loadConfig())
        #expect(loaded.feelingMemoMaxLength == 10)

        let other = TestDefaults()
        defer { other.tearDown() }
        AppConfigStore(defaults: other.defaults).saveConfig(
            AppConfig(
                minSupportedVersion: "1.0.0", agreements: LaunchFixtures.currentAgreements,
                bookTitleMaxLength: 100, bookAuthorMaxLength: 100))
        let old = try #require(AppConfigStore(defaults: other.defaults).loadConfig())
        #expect(old.feelingMemoMaxLength == nil)
    }
}
