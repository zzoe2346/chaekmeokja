import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 세 탭 윗줄 오른쪽 버튼(SEO-252): 설정은 세 탭 모두, 사용 안내는 서재에만.
/// 목적지는 화면 모델 값으로, 어느 화면이 버튼을 그리는지는 소스(주석 뺌)로 본다.
@Suite
@MainActor
struct TabSettingsButtonTests {
    @Test(
        """
        SEO-252 V3 내 문장·해보기 탭에서 설정 버튼 → 그 탭 경로 끝이 AppRoute.settings, 경로 1칸 늘어남. \
        대조군: 서재 openSettings()도 같은 목적지
        """
    )
    func settingsOpensFromEveryTab() async throws {
        let sentences = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(MySentencesFixtures.page([])))
        ).model
        let sentencesBefore = sentences.path.count
        sentences.openSettings()
        #expect(sentences.path.last == AppRoute.settings)
        #expect(sentences.path.count == sentencesBefore + 1)

        let actions = ActionListHarness(
            actionsAPI: FakeActionsAPI(todo: [], done: [])
        ).model
        let actionsBefore = actions.path.count
        actions.openSettings()
        #expect(actions.path.last == AppRoute.settings)
        #expect(actions.path.count == actionsBefore + 1)

        // 대조군: 서재 설정 버튼과 같은 목적지다.
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await library.model.onAppear()
        library.model.openSettings()
        #expect(library.model.path.last == AppRoute.settings)
        #expect(sentences.path.last == library.model.path.last)
        #expect(actions.path.last == library.model.path.last)
    }

    @Test(
        """
        SEO-252 V4 세 탭 윗줄 → LibraryView·MySentencesView·ActionListView에 systemImage: "gearshape" 1번씩, \
        그 버튼 식이 model.openSettings()를 부름. 대조군: 같은 읽기가 서재의 설정 버튼 식을 찾음
        """
    )
    func everyTabDrawsSettingsButton() throws {
        for path in [Self.library, Self.mySentences, Self.actionList] {
            let code = try SectionHeaderSource.code(path)
            #expect(DSSource.count(of: #"systemImage: "gearshape""#, in: code) == 1, "\(path)")
            let buttons = MovedCopy.calls(named: "Button", in: code).filter { $0.contains(#""gearshape""#) }
            #expect(buttons.count == 1, "\(path)")
            #expect(buttons.allSatisfy { $0.contains("model.openSettings()") }, "\(path): \(buttons)")
        }

        // 대조군: 같은 식 찾기가 설정 버튼과 그 동작을 한 식으로 읽는다.
        let sample = """
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
            }
            """
        let found = MovedCopy.calls(named: "Button", in: sample)
        #expect(found.count == 1)
        #expect(found.allSatisfy { $0.contains("model.openSettings()") })
    }

    @Test(
        """
        SEO-252 V5 사용 안내 버튼 → MySentencesView·ActionListView에 "questionmark.circle" 0번. \
        대조군: LibraryView에는 1번
        """
    )
    func guideButtonOnlyInLibrary() throws {
        for path in [Self.mySentences, Self.actionList] {
            let code = try SectionHeaderSource.code(path)
            #expect(DSSource.count(of: #""questionmark.circle""#, in: code) == 0, "\(path)")
            #expect(DSSource.count(of: #"systemImage: "gearshape""#, in: code) == 1, "\(path)")
        }

        // 대조군
        let library = try SectionHeaderSource.code(Self.library)
        #expect(DSSource.count(of: #""questionmark.circle""#, in: library) == 1)
    }

    private static let library = "Library/LibraryView.swift"
    private static let mySentences = "MySentences/MySentencesView.swift"
    private static let actionList = "Actions/ActionListView.swift"
}
