import APIClient
import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 결산 공유 시트: 시안 고르기, 소개할 문장 고르기(기본 울림 최고, 2개 이상일 때만), "공유하기"에서 그때 만들기,
/// 결산 화면과 개발 도구에서 여는 길.
@MainActor
@Suite
struct FinishShareSheetTests {
    private static func folder() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "finish-share-sheet-\(UUID().uuidString)", isDirectory: true)
    }

    private static func data(sentences: [FinishShareData.Sentence]) -> FinishShareData {
        var data = FinishShareFixtures.data
        data.sentences =
            FinishShareData.make(
                sessionDate: nil, summary: FinishShareFixtures.summary, book: nil, bookId: nil, fallbackTitle: "책",
                sentences: sentences
            ).sentences
        data.savedCount = sentences.count
        return data
    }

    @Test(
        "FINISH-SHARE V8 공유 시트를 엶 → 시안 S1, 소개할 문장은 울림이 가장 높은 \"천천히 읽은 문장만 내 것이 된다\", 고르기 보임. 문장 자리 2를 고름 → 판 문장이 그 문장, 시안을 바꿔도 유지. 대조군: 고르기 전 판 문장은 울림 최고"
    )
    func defaultQuoteIsHighestAndCanChange() {
        let model = FinishShareModel(data: FinishShareFixtures.data, maker: CountingShareMaker())

        #expect(model.style == .s1)
        #expect(model.showsQuotePicker)
        #expect(model.quoteIndex == 0)
        #expect(model.card.quote == "천천히 읽은 문장만 내 것이 된다")
        #expect(model.card.rating == 5)
        #expect(model.data.sentences.map(\.rating) == [5, 5, 4, 3, nil])

        model.selectQuote(2)
        #expect(model.card.quote == "기록하지 않은 생각은 금방 흩어진다")
        #expect(model.card.rating == 4)
        model.select(.s5)
        #expect(model.card.style == .s5)
        #expect(model.card.quote == "기록하지 않은 생각은 금방 흩어진다")
        #expect(model.card(for: .s2).quote == "기록하지 않은 생각은 금방 흩어진다")

        // 범위 밖 자리는 무시한다.
        model.selectQuote(9)
        #expect(model.quoteIndex == 2)
    }

    @Test(
        "FINISH-SHARE V8 이번에 남긴 문장 0개 → 고르기 숨김, 판 문장 nil. 1개 → 고르기 숨김, 판 문장은 그 문장. 대조군: 2개 → 고르기 보임"
    )
    func quotePickerNeedsTwoSentences() {
        let none = FinishShareModel(data: Self.data(sentences: []), maker: CountingShareMaker())
        #expect(!none.showsQuotePicker)
        #expect(none.card.quote == nil)

        let one = FinishShareModel(
            data: Self.data(sentences: [.init(text: "하나뿐인 문장", rating: 2)]), maker: CountingShareMaker())
        #expect(!one.showsQuotePicker)
        #expect(one.card.quote == "하나뿐인 문장")

        // 대조군
        let two = FinishShareModel(
            data: Self.data(sentences: [.init(text: "울림 2", rating: 2), .init(text: "울림 4", rating: 4)]),
            maker: CountingShareMaker())
        #expect(two.showsQuotePicker)
        #expect(two.card.quote == "울림 4")
    }

    @Test(
        "FINISH-SHARE V9 \"공유하기\" → 그때 고른 시안으로 MP4를 만들고 iOS 공유 시트에 넘김(sharing). 같은 판으로 다시 누르면 다시 만들지 않음. 대조군: 시안을 바꾸면 새로 만듦, 열기만 하면 만들지 않음",
        .timeLimit(.minutes(1))
    )
    func sharesWhenTapped() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let maker = CountingShareMaker()
        let model = FinishShareModel(data: FinishShareFixtures.data, maker: maker, folder: folder)
        #expect(maker.log.videos.isEmpty)
        #expect(model.sharing == nil)

        model.select(.s3)
        let file = try #require(await model.share())

        #expect(maker.log.videos == [.s3])
        guard case .video(let url) = file else {
            Issue.record("영상이 아니다: \(file)")
            return
        }
        #expect(url.lastPathComponent == "insaengmunjang-S3.mp4")
        #expect(model.sharing == file)
        #expect(model.phase == .idle)
        #expect(model.notice == nil)

        model.sharing = nil
        _ = await model.share()
        #expect(maker.log.videos == [.s3])
        #expect(model.sharing == file)

        // 대조군: 다른 시안이면 새로 만든다.
        model.select(.s6)
        _ = await model.share(presents: false)
        #expect(maker.log.videos == [.s3, .s6])
    }

    @Test(
        "FINISH-SHARE V6 영상 쓰기가 실패 → 공유 파일은 같은 시안의 PNG, 이미지 안내 한 줄. 둘 다 실패 → failed, 실패 안내, 공유 시트 안 뜸. 대조군: 영상이 되면 MP4, 안내 없음",
        .timeLimit(.minutes(1))
    )
    func fallsBackToImage() async throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }

        let failing = FinishShareModel(
            data: FinishShareFixtures.data, style: .s2, maker: CountingShareMaker(videoFails: true),
            folder: folder.appending(path: "a"))
        let image = try #require(await failing.share())
        guard case .image(let imageURL) = image else {
            Issue.record("이미지가 아니다: \(image)")
            return
        }
        #expect(imageURL.lastPathComponent == "insaengmunjang-S2.png")
        #expect(FileManager.default.fileExists(atPath: imageURL.path))
        #expect(failing.notice == "영상을 만들지 못해 이미지로 공유해요")
        #expect(failing.sharing == image)

        let broken = FinishShareModel(
            data: FinishShareFixtures.data, maker: CountingShareMaker(videoFails: true, imageFails: true),
            folder: folder.appending(path: "c"))
        #expect(await broken.share() == nil)
        #expect(broken.phase == .failed)
        #expect(broken.sharing == nil)
        #expect(broken.notice == "공유할 파일을 만들지 못했어요")

        // 대조군: 영상이 되면 영상.
        let working = FinishShareModel(
            data: FinishShareFixtures.data, maker: CountingShareMaker(), folder: folder.appending(path: "b"))
        guard case .video(let videoURL) = try #require(await working.share()) else {
            Issue.record("영상이 아니다")
            return
        }
        #expect(videoURL.pathExtension == "mp4")
        #expect(working.notice == nil)
    }

    @Test(
        "FINISH-SHARE V7 결산 \"공유하기\" → 공유 시트가 열리고 시안 S1, 이 책 제목, 이번 독서 \"58분\", 소개할 문장 기본은 울림 5 중 먼저 남긴 문장, 고르기 보임. 닫으면 share nil. 대조군: 열기 전 share nil",
        .timeLimit(.minutes(1))
    )
    func summaryOpensSheet() async throws {
        let log = SummaryCallLog()
        let sentences = SummaryWrapFixtures.thisSession
        let store = DataStore(
            highlightsAPI: SummaryFeelingFakeHighlightsAPI(
                log: log,
                first: .success(SummaryFeelingFixtures.page(sentences.reversed().map(SummaryWrapFixtures.highlight)))),
            highlightDetailAPI: SummaryWrapFakeDetailAPI(sentences.map(SummaryWrapFixtures.detail)),
            bookDetailAPI: SummaryFakeBookDetailAPI(log: log, [.success(SummaryFixtures.book())])
        )
        let model = SummaryModel(
            sessionId: SummaryFixtures.sessionId,
            summaryAPI: SummaryFakeSummaryAPI(log: log, [.success(SummaryWrapFixtures.summary(savedCount: 5))]),
            sessionAPI: SummaryFakeSessionAPI(log: log, [.success(SummaryFixtures.session())]),
            store: store,
            onClose: { _ in },
            shareMaker: { CountingShareMaker() }
        )
        await model.onAppear()
        #expect(model.canShare)
        #expect(model.share == nil)

        model.openShare()
        let share = try #require(model.share)
        #expect(share.style == .s1)
        #expect(share.card.bookTitle == SummaryFixtures.bookTitle)
        #expect(share.card.stats.first?.value == "58분")
        #expect(share.card.quote == "먼저 남긴 울림 5")
        #expect(share.showsQuotePicker)
        #expect(share.data.sentences.count == 5)

        model.closeShare()
        #expect(model.share == nil)
    }

    @Test(
        "FINISH-SHARE V10 개발 도구 \"공유 시트 열기 (가짜 결산)\"를 표지 그림 없음, 문장 0개, 해보기 있음, 3분으로 → 시트의 표지 그림 nil, 고르기 숨김, 판 문장 nil, 숫자 3분·4장·2개. 대조군: 표지 그림 있음, 문장 여러 개(긴 문장), 해보기 없음, 2시간 10분 → 그림 있음, 고르기 보임, 문장 6개, 숫자 2시간 10분·6개·4장"
    )
    func devToolOpensSheetWithFakeOptions() throws {
        let harness = DevToolsHarness()
        defer { harness.tearDown() }
        #expect(harness.tools.share == nil)

        harness.tools.shareOptions = FinishShareFakeOptions(
            hasCover: false, sentences: .none, hasActions: true, readLength: .short)
        harness.tools.openFakeShare()

        let plain = try #require(harness.tools.share)
        #expect(plain.cover == nil)
        #expect(plain.data.coverURL == nil)
        #expect(!plain.showsQuotePicker)
        #expect(plain.card.quote == nil)
        #expect(plain.card.stats.map(\.value) == ["3분", "4장", "2개"])
        #expect(plain.card.bookTitle == FinishShareFixtures.bookTitle)

        harness.tools.closeShare()
        #expect(harness.tools.share == nil)

        // 대조군: 반대 조건.
        harness.tools.shareOptions = FinishShareFakeOptions(
            hasCover: true, sentences: .many, hasActions: false, readLength: .long)
        harness.tools.openFakeShare()
        let rich = try #require(harness.tools.share)
        #expect(rich.cover != nil)
        #expect(rich.data.coverURL == FinishShareFixtures.coverURL)
        #expect(rich.showsQuotePicker)
        #expect(rich.data.sentences.count == 6)
        #expect(rich.card.quote == "천천히 읽은 문장만 내 것이 된다")
        #expect(rich.card.stats.map(\.value) == ["2시간 10분", "6개", "4장"])
        #expect(rich.data.actions.isEmpty)
    }
}

/// 만든 시안을 남기는 공유 파일 만들기 가짜. 실패하도록 정할 수 있고, 되면 빈 파일을 쓴다.
@MainActor
private final class ShareMakerLog {
    var videos: [FinishShareStyle] = []
}

@MainActor
private struct CountingShareMaker: FinishShareMaking {
    var videoFails = false
    var imageFails = false
    let log = ShareMakerLog()

    func writeVideo(
        card: FinishShareCard, cover: UIImage?, to url: URL, progress: @MainActor (Double) -> Void
    ) async throws {
        log.videos.append(card.style)
        if videoFails { throw FinishShareError.writerUnavailable }
        progress(1)
        try Data([0]).write(to: url)
    }

    func writeImage(card: FinishShareCard, cover: UIImage?, to url: URL) throws {
        if imageFails { throw FinishShareError.frameFailed }
        try Data([0]).write(to: url)
    }
}
