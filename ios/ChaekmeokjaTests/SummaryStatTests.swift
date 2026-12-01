import DesignSystem
import SwiftUI
import Testing
import UIKit

@testable import Chaekmeokja

/// 독서 완료(S11) 숫자 칸(DS `StatLine.Cell`, SEO-232)이 긴 값에서도 한 줄로 남는지 잰 높이로 본다.
@MainActor
@Suite
struct SummaryStatTests {
    @Test(
        "ACT-05 V8 너비 120pt, 글자 크기 large에서 \"1시간 16분\" 칸 높이 ≤ \"0장\" 칸 높이 + 0.5. 대조군: 줄 제한 없는 title 굵은 글자 \"1시간 16분\"은 \"0장\"보다 높다"
    )
    func longValueStaysOneLine() {
        let long = measure(StatLine.Cell(StatLine.Item(value: "1시간 16분", label: "읽은 시간")))
        let short = measure(StatLine.Cell(StatLine.Item(value: "0장", label: "찍은 사진")))
        #expect(long.height <= short.height + 0.5, "긴 값 \(long.height), 짧은 값 \(short.height)")

        // 대조군: 줄 제한이 없으면 같은 너비에서 긴 값이 두 줄이 된다.
        let longText = measure(Text("1시간 16분").font(.title.bold()))
        let shortText = measure(Text("0장").font(.title.bold()))
        #expect(longText.height > shortText.height, "긴 글자 \(longText.height), 짧은 글자 \(shortText.height)")
    }

    /// 글자 크기 large, 너비 120pt를 제안해 크기를 잰다.
    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))
            .sizeThatFits(in: CGSize(width: 120, height: CGFloat.greatestFiniteMagnitude))
    }
}
