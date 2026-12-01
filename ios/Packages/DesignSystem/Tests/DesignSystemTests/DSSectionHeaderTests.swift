import DesignSystem
import Foundation
import SwiftUI
import Testing

/// 탭·상세 화면 소제목 부품 `DSSectionHeader`(SEO-252). 글자 역할과 색은 값으로,
/// 머리글 표시는 소스(주석 줄 뺌)로 보고 옛 카드 안 소제목 모양을 대조군으로 둔다.
@MainActor
@Suite
struct DSSectionHeaderTests {
    @Test(
        """
        SEO-252 V6 DSSectionHeader → textStyle .itemTitle(글꼴 .headline, 고딕 17 SemiBold), color .ink. \
        대조군: 옛 소제목 역할 .sectionTitle(.footnote SemiBold)과 색 .inkSecondary·.brand와는 다름
        """
    )
    func styleAndColor() {
        _ = DSSectionHeader("이어서 하기")
        #expect(DSSectionHeader.textStyle == .itemTitle)
        #expect(DSSectionHeader.textStyle.font == Font.headline)
        #expect(DSSectionHeader.color == .ink)

        // 대조군: 옛 소제목 모양과 가른다.
        #expect(DSSectionHeader.textStyle != .sectionTitle)
        #expect(DSSectionHeader.textStyle.font != DSTextStyle.sectionTitle.font)
        #expect(DSSectionHeader.color != .inkSecondary)
        #expect(DSSectionHeader.color != .brand)
    }

    @Test(
        """
        SEO-252 V13 VoiceOver → DSSectionHeader.swift와 DSTabTitle.swift(주석 줄 뺌)에 \
        .accessibilityAddTraits(.isHeader) 1번 이상, DSSectionHeader.swift에 .font( 0번. \
        대조군: 같은 셈이 머리글 표시 없는 글자에서는 0번
        """
    )
    func headersAreAccessibilityHeaders() throws {
        let header = try Self.code("Components/DSSectionHeader.swift")
        #expect(Self.count(of: ".accessibilityAddTraits(.isHeader)", in: header) >= 1)
        #expect(Self.count(of: ".font(", in: header) == 0)
        let tabTitle = try Self.code("Components/DSTabTitle.swift")
        #expect(Self.count(of: ".accessibilityAddTraits(.isHeader)", in: tabTitle) >= 1)

        // 대조군
        let plain = """
            Text(title)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.brand)
            """
        #expect(Self.count(of: ".accessibilityAddTraits(.isHeader)", in: plain) == 0)
    }

    @Test(
        """
        SEO-252 V14 (더함) 컴포넌트 보기 → component "DSSectionHeader", file "DSSectionHeader", 칸 1개 이상인 묶음 1개. \
        대조군: .tabTitle 묶음도 1개
        """
    )
    func galleryShowsSectionHeader() throws {
        let sections = ComponentGallery.sections
        let matches = sections.filter { $0.component == "DSSectionHeader" }
        #expect(matches.count == 1)
        let section = try #require(matches.first)
        #expect(section.file == "DSSectionHeader")
        #expect(section.cells.count >= 1)

        // 대조군: 같은 거름이 있는 묶음을 찾는다.
        #expect(sections.filter { $0.component == ".tabTitle" }.count == 1)
    }

    // MARK: - 소스 읽기

    private static var sourcesRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem", isDirectory: true)
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀 글.
    private static func code(_ path: String) throws -> String {
        try String(contentsOf: sourcesRoot.appendingPathComponent(path), encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
