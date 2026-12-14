import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 탭 윗줄 오른쪽 버튼: 설정은 홈에만, 사용 안내 버튼은 없다.
/// 목적지는 화면 모델 값으로, 어느 화면이 버튼을 그리는지는 소스(주석 뺌)로 본다.
@Suite
@MainActor
struct TabSettingsButtonTests {
    @Test("홈에서 설정 버튼 → 홈 경로 끝이 AppRoute.settings, 경로 1칸 늘어남")
    func settingsOpensFromHome() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await library.model.onAppear()
        let before = library.model.path.count
        library.model.openSettings()
        #expect(library.model.path.last == AppRoute.settings)
        #expect(library.model.path.count == before + 1)
    }

    @Test(
        "탭 윗줄 → 설정 버튼(\"gearshape\")은 홈(LibraryView)에만 있고 model.openSettings()를 부름. 서재(ShelfView)·문장(MySentencesView)·기록(StatsView)에는 0번"
    )
    func onlyHomeDrawsSettingsButton() throws {
        let home = try SectionHeaderSource.code(Self.library)
        let buttons = MovedCopy.calls(named: "Button", in: home).filter { $0.contains(#""gearshape""#) }
        #expect(buttons.count >= 1)
        #expect(buttons.allSatisfy { $0.contains("model.openSettings()") }, "\(buttons)")

        for path in [Self.shelf, Self.mySentences, Self.stats] {
            let code = try SectionHeaderSource.code(path)
            #expect(DSSource.count(of: #""gearshape""#, in: code) == 0, "\(path)")
        }
    }

    @Test(
        "V5 사용 안내 버튼 → MySentencesView·LibraryView에 \"questionmark.circle\" 0번(홈의 ? 버튼도 뺌). 대조군: 같은 셈이 그 심볼을 쓴 버튼 글자에서는 1번"
    )
    func guideButtonOnlyInLibrary() throws {
        for path in [Self.mySentences, Self.library] {
            let code = try SectionHeaderSource.code(path)
            #expect(DSSource.count(of: #""questionmark.circle""#, in: code) == 0, "\(path)")
        }

        // 대조군: 같은 셈이 심볼을 쓴 버튼 글자에서는 찾는다.
        let sample = #"Label("사용 안내", systemImage: "questionmark.circle")"#
        #expect(DSSource.count(of: #""questionmark.circle""#, in: sample) == 1)
    }

    private static let library = "Library/LibraryView.swift"
    private static let mySentences = "MySentences/MySentencesView.swift"
    private static let shelf = "Shelf/ShelfView.swift"
    private static let stats = "Stats/StatsView.swift"
}
