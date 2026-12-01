import DesignSystem
import SwiftUI
import Testing
import UIKit

/// 본문 동작 캡슐 `.dsCapsule`(SEO-228).
@MainActor
@Suite
struct DSCapsuleTests {
    @Test(
        "SEO-228 V1 DSCapsuleKind.tint.parts → 글자 brand, 면 brandTint, 높이 34, 누르는 칸 44, 아이콘 붙음 / .filled → 글자 onBrand, 면 brand, 34, 44, 아이콘. DSSize.capsuleHeight == 34. 대조군: 두 갈래 parts는 다르다"
    )
    func kindParts() {
        let tint = DSCapsuleKind.tint.parts
        #expect(tint.foreground == .brand)
        #expect(tint.background == .brandTint)
        #expect(tint.height == 34)
        #expect(tint.tapHeight == 44)
        #expect(tint.showsIcon == true)

        let filled = DSCapsuleKind.filled.parts
        #expect(filled.foreground == .onBrand)
        #expect(filled.background == .brand)
        #expect(filled.height == 34)
        #expect(filled.tapHeight == 44)
        #expect(filled.showsIcon == true)

        #expect(DSSize.capsuleHeight == 34)

        // 대조군: 옅은 캡슐과 꽉 찬 캡슐은 같은 모양이 아니다.
        #expect(tint != filled)
    }

    @Test(
        "SEO-228 V1 Label 버튼에 .dsCapsule()·.dsCapsule(.filled)을 달면 → 누르는 높이 44pt 이상. 대조군: 수식어 없는 같은 Label 버튼은 44pt 미만"
    )
    func tapHeight() {
        let tint = measure(
            Button {
            } label: {
                Label("책 보기", systemImage: "book")
            }.dsCapsule())
        let filled = measure(
            Button {
            } label: {
                Label("독서 시작", systemImage: "book.fill")
            }.dsCapsule(.filled))
        let defaulted = measure(
            Button {
            } label: {
                Label("책 보기", systemImage: "book")
            }.dsCapsule(.tint))
        let plain = measure(
            Button {
            } label: {
                Label("책 보기", systemImage: "book")
            })

        #expect(tint.height >= 44, "옅은 캡슐 높이 \(tint.height)")
        #expect(filled.height >= 44, "꽉 찬 캡슐 높이 \(filled.height)")
        #expect(defaulted.height >= 44, "옅은 캡슐(.tint) 높이 \(defaulted.height)")
        // 대조군: 44pt는 수식어가 만든다.
        #expect(plain.height < 44, "수식어 없는 버튼 높이 \(plain.height)")
    }

    @Test("SEO-228 V1 컴포넌트 보기 Button 묶음 → 칸 \"캡슐\"과 \"꽉 찬 캡슐\"이 있다. 대조군: 같은 묶음에 \"주요\" 칸이 있다")
    func galleryCells() throws {
        let sections = ComponentGallery.sections
        let button = try #require(
            sections.first { $0.component == "Button" }, "Button 칸 묶음이 없다: \(sections.map(\.component))")
        let titles = button.cells.map(\.title)

        #expect(titles.contains("캡슐"), "Button 칸: \(titles)")
        #expect(titles.contains("꽉 찬 캡슐"), "Button 칸: \(titles)")
        // 대조군
        #expect(titles.contains("주요"), "Button 칸: \(titles)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
