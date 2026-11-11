import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DSButtonTests {
    @Test("IOS-03 V5 주요·보조·유리 버튼 \"저장\"은 너비·높이 44pt 이상이고 주요 버튼 높이는 50pt 이상이다")
    func minimumSizes() {
        let primary = measure(Button("저장") {}.dsPrimary())
        let secondary = measure(Button("저장") {}.dsSecondary())
        let glass = measure(Button("저장") {}.dsGlass())
        let glassProminent = measure(Button("저장") {}.dsGlass(prominent: true))

        for (name, size) in [
            ("주요", primary), ("보조", secondary), ("유리", glass), ("강조 유리", glassProminent),
        ] {
            #expect(size.width >= 44, "\(name) 너비 \(size.width)")
            #expect(size.height >= 44, "\(name) 높이 \(size.height)")
        }
        #expect(primary.height >= 50, "주요 높이 \(primary.height)")
    }

    @Test("IOS-03 V6 긴 글자 주요 버튼은 가장 큰 접근성 크기와 너비 390pt에서 기본 크기보다 높고 너비 390pt 이하다")
    func largestAccessibilitySize() {
        let title = "저장하고 다음으로 넘어가기"
        let regular = measure(
            Button(title) {}.dsPrimary()
                .environment(\.dynamicTypeSize, .large)
        )
        let largest = measure(
            Button(title) {}.dsPrimary()
                .environment(\.dynamicTypeSize, .accessibility5)
        )

        #expect(largest.height > regular.height, "가장 큰 크기 \(largest.height), 기본 \(regular.height)")
        #expect(largest.width <= 390, "가장 큰 크기 너비 \(largest.width)")
    }

    @Test("IOS-03 V22 주요·보조·유리 버튼 모양은 캡슐이고 DSRadius.md 둥근 사각형과 같지 않다")
    func capsuleShape() {
        let kinds: [DSButtonKind] = [.primary, .secondary, .glass(prominent: false), .glass(prominent: true)]
        for kind in kinds {
            #expect(kind.borderShape == .capsule, "\(kind) 모양이 캡슐이 아니다")
            #expect(
                kind.borderShape != .roundedRectangle(radius: DSRadius.md),
                "\(kind) 모양이 DSRadius.md 둥근 사각형과 같다"
            )
        }
    }

    @Test("QA6-05 가로 채움 주요 버튼 \"시작하기\"는 너비 390pt를 다 쓰고, 대조군 기본 주요 버튼은 그보다 좁다. 높이는 둘 다 50pt 이상")
    func fullWidthPrimary() {
        let full = measure(Button("시작하기") {}.dsPrimary(fullWidth: true))
        let regular = measure(Button("시작하기") {}.dsPrimary())

        #expect(full.width >= 389, "가로 채움 너비 \(full.width)")
        #expect(regular.width < 300, "기본 너비 \(regular.width)")
        #expect(full.height >= 50, "가로 채움 높이 \(full.height)")
    }

    /// 너비 390pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
