import Foundation
import Testing

@testable import Chaekmeokja

/// `-screen catalog`의 화면·상태 목록과 그 목록에서 연 화면(SEO-222).
@MainActor
@Suite
struct ScreenCatalogTests {
    /// (화면, 상태) 짝의 줄.
    private static func entry(_ screen: Screen, _ state: ScreenState) throws -> ScreenCatalogEntry {
        try #require(ScreenCatalog.entries.first { $0.screen == screen && $0.state == state })
    }

    // MARK: V2 상태 목록

    @Test("SEO-222 V2 카탈로그에 되짚어 보기 5개, 서재 3개, 독서 중 photoLimit, 책 추가 duplicate, 해보기 탭 deletedToast 줄이 있다")
    func listedStatesArePresent() {
        let expected: [(Screen, ScreenState)] = [
            (.review, .standard),
            (.review, .mixedDigesting),
            (.review, .lowOcr),
            (.review, .uploading),
            (.review, .allDigesting),
            (.library, .standard),
            (.library, .empty),
            (.library, .failed),
            (.reading, .photoLimit),
            (.bookAdd, .duplicate),
            (.actions, .deletedToast),
        ]
        for (screen, state) in expected {
            #expect(
                ScreenCatalog.entries.contains { $0.screen == screen && $0.state == state },
                "카탈로그에 \(screen.rawValue) \(state.rawValue) 줄이 없다")
        }
    }

    // MARK: V4 -screen catalog와 목록 화면

    @Test("SEO-222 V4 -screen catalog → 카탈로그를 연다, Screen으로는 읽히지 않는다. 대조군: -screen library나 인자 없음 → 카탈로그 아님")
    func catalogArgument() {
        let catalog = ["Chaekmeokja", "-screen", "catalog"]
        #expect(ScreenCatalog.isRequested(catalog))
        #expect(Screen(arguments: catalog) == nil)

        #expect(!ScreenCatalog.isRequested(["Chaekmeokja", "-screen", "library"]))
        #expect(!ScreenCatalog.isRequested(["Chaekmeokja"]))
        #expect(!ScreenCatalog.isRequested(["Chaekmeokja", "-screen"]))
    }

    @Test("SEO-222 V4 카탈로그 묶음 → 이름이 겹치지 않고 비지 않으며, 줄은 자기 묶음에 들고, 묶음 순서는 줄에서 처음 나온 순서다")
    func groupsCoverEntries() {
        let groups = ScreenCatalog.groups
        let entries = ScreenCatalog.entries
        #expect(!groups.isEmpty)
        #expect(Set(groups.map(\.title)).count == groups.count)

        var firstSeen: [String] = []
        for entry in entries where !firstSeen.contains(entry.group) {
            firstSeen.append(entry.group)
        }
        #expect(groups.map(\.title) == firstSeen)

        for group in groups {
            #expect(!group.title.isEmpty)
            #expect(!group.entries.isEmpty, "\(group.title) 묶음이 비었다")
            #expect(group.entries.allSatisfy { $0.group == group.title })
            #expect(group.entries.allSatisfy { !$0.title.isEmpty })
        }
        let grouped = groups.flatMap(\.entries).map(\.id)
        #expect(grouped.count == entries.count)
        #expect(Set(grouped) == Set(entries.map(\.id)))
    }

    @Test("SEO-222 V4 목록 화면 모델 → 처음엔 목록, 서재 empty 줄을 누르면 그 상태의 서재가 열리고, 닫으면 목록, 되짚어 보기 lowOcr 줄을 누르면 그 화면")
    func catalogModelOpensAndCloses() async throws {
        let model = ScreenCatalogModel()
        #expect(model.opened == nil)
        #expect(model.groups.map(\.id) == ScreenCatalog.groups.map(\.id))

        model.open(try Self.entry(.library, .empty))
        let library = try #require(model.opened)
        #expect(library.screen == .library)
        #expect(library.state == .empty)
        await library.open()
        #expect(library.appModel.state == .main)
        #expect(library.appModel.selectedTab == .library)
        let books = try await library.appModel.libraryAPI.library()
        #expect(books.readingBooks.isEmpty)

        model.close()
        #expect(model.opened == nil)

        model.open(try Self.entry(.review, .lowOcr))
        let review = try #require(model.opened)
        #expect(review.screen == .review)
        #expect(review.state == .lowOcr)
        await review.open()
        #expect(review.appModel.presentedSession == .review(sessionId: ScreenLaunch.sessionId))
    }

    // MARK: V5 목록이 모든 화면·상태를 담는다

    @Test("SEO-222 V5 카탈로그 → Screen의 case마다 standard 줄이 있고, standard가 아닌 ScreenState case마다 줄이 있고, id가 겹치지 않는다")
    func catalogCoversEveryScreenAndState() {
        let entries = ScreenCatalog.entries
        for screen in Screen.allCases {
            #expect(
                entries.contains { $0.screen == screen && $0.state == .standard },
                "\(screen.rawValue)의 standard 줄이 없다")
        }
        for state in ScreenState.allCases where state != .standard {
            #expect(entries.contains { $0.state == state }, "\(state.rawValue) 상태의 줄이 없다")
        }
        #expect(Set(entries.map(\.id)).count == entries.count)
    }

    @Test(
        "SEO-222 V5 카탈로그 줄의 id와 실행 인자 → \"review.lowOcr\", [-screen review -state lowOcr], standard는 [-screen library]. 줄마다 인자가 그 화면·상태로 읽힌다"
    )
    func entryArgumentsRoundTrip() throws {
        let lowOcr = try Self.entry(.review, .lowOcr)
        #expect(lowOcr.id == "review.lowOcr")
        #expect(lowOcr.arguments == ["-screen", "review", "-state", "lowOcr"])
        let library = try Self.entry(.library, .standard)
        #expect(library.id == "library.standard")
        #expect(library.arguments == ["-screen", "library"])

        for entry in ScreenCatalog.entries {
            let arguments = ["Chaekmeokja"] + entry.arguments
            #expect(Screen(arguments: arguments) == entry.screen, "\(entry.id)")
            #expect(ScreenState(arguments: arguments) == entry.state, "\(entry.id)")
            #expect(!ScreenCatalog.isRequested(arguments), "\(entry.id)")
        }
    }

    @Test("SEO-222 V5 카탈로그의 모든 줄을 ScreenLaunch로 열면 → 그 화면·상태로 열리고 시작 분기를 지난다(launching만 시작 중에 남는다)")
    func everyEntryOpens() async {
        for entry in ScreenCatalog.entries {
            let launch = ScreenLaunch(entry.screen, state: entry.state)
            await launch.open()

            #expect(launch.screen == entry.screen, "\(entry.id)")
            #expect(launch.state == entry.state, "\(entry.id)")
            if entry.screen == .launching {
                #expect(launch.appModel.state == .launching, "\(entry.id)")
            } else {
                #expect(launch.appModel.state != .launching, "\(entry.id)")
            }
        }
    }

    // MARK: V6 갤러리 스크립트가 읽는 줄

    @Test("SEO-222 V6 ScreenCatalog.dumpLines() → 줄 순서대로 \"묶음\\t제목\\tscreen\\tstate\" 한 줄씩")
    func dumpLinesMatchEntries() throws {
        let lines = ScreenCatalog.dumpLines()
        let entries = ScreenCatalog.entries
        try #require(lines.count == entries.count)
        for (line, entry) in zip(lines, entries) {
            let fields = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            #expect(fields == [entry.group, entry.title, entry.screen.rawValue, entry.state.rawValue])
        }
        let lowOcr = try Self.entry(.review, .lowOcr)
        #expect(lines.contains("\(lowOcr.group)\t\(lowOcr.title)\treview\tlowOcr"))
    }
}
