import SwiftUI

/// 앱 이름 글자 "인생문장". 탭 제목 역할(본명조 900 24pt)이라 다른 탭 제목, 앱 아이콘·로고와 같은 굵기다.
/// 홈 탭 윗줄 왼쪽 `ToolbarItem`에 둔다(제목은 `.toolbar(removing: .title)`로 뺀다). 다른 탭의 큰 제목(`.tabTitle`)과 같은 자리다.
public struct AppWordmark: View {
    let title: String

    public init(_ title: String) {
        self.title = title
    }

    /// 이름 끝에 앱 아이콘처럼 초록 점(`brand`)을 하나 찍는다. 점은 그림이라 VoiceOver는 이름만 읽는다.
    public var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: AppWordmarkMetrics.dotGap) {
            Text(title)
                .dsTextStyle(.tabTitle)
                .foregroundStyle(DSColor.ink)
                .lineLimit(1)
                .fixedSize()
            Circle()
                .fill(DSColor.brand)
                .frame(width: AppWordmarkMetrics.dotSize, height: AppWordmarkMetrics.dotSize)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 앱 이름 끝 점의 크기와 글자와의 틈(아이콘의 점 비율을 24pt 글자에 맞춤).
enum AppWordmarkMetrics {
    static let dotSize: CGFloat = 6
    static let dotGap: CGFloat = 2
}
