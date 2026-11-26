import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `-screen <case>`로 독서 세션 흐름과 시트를 가짜 데이터로 바로 여는 것(SEO-170).
@MainActor
@Suite
struct ScreenLaunchSessionTests {
    @Test("SEO-170 V1 새 case 9개는 -screen <이름>으로 읽힌다")
    func newCasesParse() {
        let expected: [(String, Screen)] = [
            ("reading", .reading),
            ("capture", .capture),
            ("review", .review),
            ("bookAdd", .bookAdd),
            ("bookPicker", .bookPicker),
            ("guide", .guide),
            ("bookFilter", .bookFilter),
            ("openSourceLicenses", .openSourceLicenses),
            ("launching", .launching),
        ]
        for (name, screen) in expected {
            #expect(Screen(arguments: ["Chaekmeokja", "-screen", name]) == screen)
        }
    }

    @Test("SEO-170 V1 -screen reading으로 열면 → 열린 세션의 독서 중 화면이 뜬다")
    func readingOpens() async throws {
        let launch = ScreenLaunch(.reading)
        await launch.open()
        let model = launch.appModel

        #expect(launch.content == .root)
        #expect(model.state == .main)
        #expect(model.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        let session = try await model.sessionReadingAPI.session(id: ScreenLaunch.sessionId)
        #expect(session.status == .open)
    }

    @Test("SEO-170 V1 -screen capture로 열면 → 세션의 촬영 화면 하나만 그린다")
    func captureOpens() async {
        let launch = ScreenLaunch(.capture)
        await launch.open()

        #expect(launch.content == .alone(.capture))
        #expect(launch.makeCaptureModel().sessionId == ScreenLaunch.sessionId)
    }

    @Test("SEO-170 V1 -screen review로 열면 → 세션의 되짚어 보기 화면이 뜬다")
    func reviewOpens() async {
        let launch = ScreenLaunch(.review)
        await launch.open()

        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.presentedSession == .review(sessionId: ScreenLaunch.sessionId))
    }

    @Test("SEO-170 V2 -screen review의 가짜 → 다 읽은 사진 2장 이상, 표시한 문장, 펼칠 다른 문장이 있다")
    func reviewHasPhotosAndSentences() async throws {
        let launch = ScreenLaunch(.review)
        await launch.open()
        let model = launch.appModel

        let fetch = try await model.reviewAPI.review(sessionId: ScreenLaunch.sessionId, ifNoneMatch: nil)
        let fresh: SessionReview? = if case .fresh(let review, _) = fetch { review } else { nil }
        let review = try #require(fresh)
        #expect(review.photos.count >= 2)
        #expect(review.photos.allSatisfy { $0.status == .ready })
        #expect(review.photos.contains { !$0.marked.isEmpty })

        let withOthers = try #require(review.photos.first { $0.otherSentenceCount > 0 })
        let sentences = try await model.reviewSentencesAPI.sentences(photoId: withOthers.photoId)
        #expect(!sentences.isEmpty)
        #expect(sentences.allSatisfy { !$0.text.isEmpty })

        for photo in review.photos {
            await #expect(throws: Never.self) {
                _ = try await model.photosAPI.imageURL(photoId: photo.photoId)
            }
        }
    }

    @Test("SEO-170 V1 -screen bookAdd로 열면 → 서재 위에 추가 모드의 책 추가 시트가 뜬다")
    func bookAddOpens() async {
        let launch = ScreenLaunch(.bookAdd)
        await launch.open()

        #expect(launch.content == .sheet(.bookAdd))
        #expect(launch.appModel.state == .main)
        #expect(launch.makeBookAddModel().mode == .add)
    }

    @Test("SEO-170 V1 -screen bookPicker로 열면 → 서재 위에 고를 책이 있는 책 고르기 시트가 뜬다")
    func bookPickerOpens() async {
        let launch = ScreenLaunch(.bookPicker)
        await launch.open()

        #expect(launch.content == .sheet(.bookPicker))
        #expect(launch.appModel.state == .main)
        let picker = launch.makeBookPickerModel()
        await picker.onAppear()
        #expect(picker.lastReadBook != nil || !picker.readingBooks.isEmpty)
    }

    @Test("SEO-170 V1 -screen guide로 열면 → 서재 위에 가이드 시트가 뜬다")
    func guideOpens() async {
        let launch = ScreenLaunch(.guide)
        await launch.open()

        #expect(launch.content == .sheet(.guide))
        #expect(launch.appModel.state == .main)
    }

    @Test("SEO-170 V1 -screen bookFilter로 열면 → 서재 위에 고를 책이 있는 책 거르기 시트가 뜬다")
    func bookFilterOpens() async {
        let launch = ScreenLaunch(.bookFilter)
        await launch.open()

        #expect(launch.content == .sheet(.bookFilter))
        #expect(launch.appModel.state == .main)
        let filter = launch.makeBookFilterModel()
        await filter.openBookSheet()
        #expect(filter.isBookSheetPresented)
        #expect(!filter.bookOptions.isEmpty)
    }

    @Test("SEO-170 V1 -screen openSourceLicenses로 열면 → 오픈소스 라이선스 화면 하나만 그린다")
    func openSourceLicensesOpens() async {
        let launch = ScreenLaunch(.openSourceLicenses)
        await launch.open()

        #expect(launch.content == .alone(.openSourceLicenses))
    }

    @Test("SEO-170 V1 -screen launching으로 열면 → 시작 분기를 돌리지 않고 시작 중 화면에 멈춘다")
    func launchingStays() async {
        let launch = ScreenLaunch(.launching)
        await launch.open()

        #expect(launch.content == .root)
        #expect(launch.appModel.state == .launching)
    }

    @Test("SEO-170 V1 기존 -screen library로 열면 → 세션 화면을 띄우지 않은 서재 그대로다")
    func libraryHasNoSession() async {
        let launch = ScreenLaunch(.library)
        await launch.open()

        #expect(launch.content == .root)
        #expect(launch.appModel.state == .main)
        #expect(launch.appModel.presentedSession == nil)
    }
}
