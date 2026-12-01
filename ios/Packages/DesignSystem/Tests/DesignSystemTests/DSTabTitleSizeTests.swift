import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

/// 탭 윗줄 제목(서재, 내 문장, 해보기)의 글자 크기(SEO-252). 큰 제목 34pt는 윗줄에서 너무 커서 탭 제목만 24pt 역할을 따로 둔다.
/// 글꼴과 크기는 값으로, 탭 제목이 그 역할을 쓰는지는 소스(주석 줄 뺌)로 본다.
@MainActor
@Suite
struct DSTabTitleSizeTests {
    @Test(
        """
        SEO-252 V27 DSTextStyle.tabTitle.font → DSFont.serif(.semibold, size: 24, relativeTo: .title2), \
        같은 글자를 재면 brandTitle보다 낮음, 컴포넌트 보기 DSTextStyle 칸에 "탭 제목". \
        대조군: brandTitle은 serif(.semibold, 34, .largeTitle) 그대로
        """
    )
    func tabTitleRoleIs24() throws {
        #expect(DSTextStyle.tabTitle.font == DSFont.serif(.semibold, size: 24, relativeTo: .title2))
        #expect(DSTextStyle.tabTitle.font != DSTextStyle.brandTitle.font)

        let tab = Self.measure(Text("해보기").dsTextStyle(.tabTitle))
        let brand = Self.measure(Text("해보기").dsTextStyle(.brandTitle))
        #expect(tab.height < brand.height, "탭 제목 \(tab), 큰 제목 \(brand)")

        let gallery = try #require(ComponentGallery.sections.first { $0.component == "DSTextStyle" })
        #expect(gallery.cells.map(\.title).contains("탭 제목"))

        // 대조군: 화면 제목이 쓰는 큰 제목은 그대로다.
        #expect(DSTextStyle.brandTitle.font == DSFont.serif(.semibold, size: 34, relativeTo: .largeTitle))
    }

    @Test(
        """
        SEO-252 V28 DSTabTitle.swift(주석 줄 뺌) → .dsTextStyle(.tabTitle) 1번 이상, .dsTextStyle(.brandTitle) 0번. \
        대조군: 같은 셈이 34pt 큰 제목을 쓰던 옛 모양에서 brandTitle 1번, tabTitle 0번
        """
    )
    func tabTitleUsesTabRole() throws {
        let source = try Self.code()
        #expect(Self.count(of: ".dsTextStyle(.tabTitle)", in: source) >= 1)
        #expect(Self.count(of: ".dsTextStyle(.brandTitle)", in: source) == 0)

        // 대조군
        let old = """
            Text(title)
                .dsTextStyle(.brandTitle)
                .foregroundStyle(DSColor.ink)
            """
        #expect(Self.count(of: ".dsTextStyle(.brandTitle)", in: old) == 1)
        #expect(Self.count(of: ".dsTextStyle(.tabTitle)", in: old) == 0)
    }

    private static func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }

    private static func code() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem/Components/DSTabTitle.swift")
        return try String(contentsOf: url, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
