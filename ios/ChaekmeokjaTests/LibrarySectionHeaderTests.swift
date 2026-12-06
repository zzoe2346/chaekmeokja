import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 홈 카드 소제목이 카드 안 맨 위 `DSCardTitle`인지.
/// 글자는 화면 모델 값으로, 어느 칸이 부품을 쓰는지는 `LibraryView.swift` 소스(주석 뺌)로 본다.
@Suite
@MainActor
struct LibrarySectionHeaderTests {
    @Test(
        "홈 sectionHeader → pending \"이어서 하기\", todayReview \"오늘의 문장\", recentHighlights \"최근 문장\""
    )
    func sectionHeaderTexts() {
        #expect(LibraryModel.sectionHeader(.pending) == "이어서 하기")
        #expect(LibraryModel.sectionHeader(.todayReview) == "오늘의 문장")
        #expect(LibraryModel.sectionHeader(.recentHighlights) == "최근 문장")
    }

    @Test(
        "홈 카드 → homeCard 안 DSCardTitle 1번, 이어서 하기·최근 문장이 homeCard(, 옛 소제목 모양 0개, 카드 밖 DSSectionHeader 0개"
    )
    func homeCardsPutTitleInside() throws {
        let code = try SectionHeaderSource.code(Self.library)
        let card = try SectionHeaderSource.body(after: "private func homeCard(", in: code)
        #expect(DSSource.callCount(of: "DSCardTitle", in: card) == 1)
        for section in ["pendingSection", "recentSection"] {
            let body = try SectionHeaderSource.body(after: "private var \(section): some View", in: code)
            #expect(DSSource.callCount(of: "homeCard", in: body) == 1, "\(section)")
        }
        #expect(SectionHeaderSource.oldHeaderCount(in: code) == 0)
        #expect(DSSource.callCount(of: "DSSectionHeader", in: code) == 0)

        // 대조군: 같은 셈이 카드 밖 소제목을 찾는다.
        #expect(
            DSSource.callCount(of: "DSSectionHeader", in: "Section { rows } header: { DSSectionHeader(title) }") == 1)
    }

    private static let library = "Library/LibraryView.swift"
}
