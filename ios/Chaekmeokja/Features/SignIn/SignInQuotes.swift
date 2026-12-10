import DesignSystem
import SwiftUI

/// 첫 화면 위쪽. 제목이 한 글자씩 나오며(글자마다 진동) 그 아래 명문장이 2.5초마다 바뀐다. 카드와 형광펜 없이 글자만. 저작권이 끝난 작가의 문장만 쓴다.
/// 문장 칸 높이는 가장 긴 문장에 맞춰 고정해, 문장이 바뀌어도 아래 버튼이 움직이지 않는다.
struct SignInQuotes: View {
    private static let emphasized = "인생문장"

    private struct Quote {
        let lines: [String]
        let source: String
    }

    private static let quotes = [
        Quote(lines: ["죽는 날까지 하늘을 우러러", "한 점 부끄럼이 없기를"], source: "윤동주, 서시"),
        Quote(lines: ["나 보기가 역겨워 가실 때에는", "말없이 고이 보내 드리우리다"], source: "김소월, 진달래꽃"),
        Quote(lines: ["아아, 사랑하는 나의 님은", "갔습니다"], source: "한용운, 님의 침묵"),
        Quote(lines: ["별 하나에 추억과", "별 하나에 사랑과"], source: "윤동주, 별 헤는 밤"),
        Quote(lines: ["박제가 되어 버린 천재를", "아시오?"], source: "이상, 날개"),
    ]
    private static let interval: Duration = .milliseconds(2500)
    private static let title = Array(String(localized: .signInHeadline))
    /// 제목 글자 하나가 나오는 간격.
    private static let typing: Duration = .milliseconds(90)

    /// 나온 제목 글자 수.
    @State private var typed = 0
    /// 제목이 다 나온 뒤에 명문장을 보인다. -1이면 아직 안 보인다.
    @State private var index = -1

    var body: some View {
        VStack(spacing: DSSpacing.s5) {
            Spacer()
            // 아직 안 나온 글자는 투명하게 그려 자리를 잡아 둔다. 글자가 나와도 줄이 움직이지 않는다.
            Text(typedTitle)
                .dsTextStyle(.heroTitle)
                // 한 줄로 둔다. 폭이 모자라면 줄을 바꾸지 않고 글자를 줄인다.
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(Text(.signInHeadline))
                .sensoryFeedback(trigger: typed) { _, new in
                    guard new > 0, new <= Self.title.count, !Self.title[new - 1].isWhitespace else { return nil }
                    return new == Self.title.count
                        ? .impact(weight: .heavy, intensity: 1) : .impact(weight: .medium, intensity: 0.75)
                }
            ZStack(alignment: .top) {
                ForEach(Self.quotes.indices, id: \.self) { item in
                    quoteView(Self.quotes[item])
                        .opacity(item == index ? 1 : 0)
                        .accessibilityHidden(item != index)
                }
            }
            .dsAnimation(DSMotion.gentle, value: index)
            Spacer()
            Spacer()
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .task {
            for count in 1...Self.title.count {
                try? await Task.sleep(for: Self.typing)
                typed = count
            }
            try? await Task.sleep(for: .milliseconds(400))
            while !Task.isCancelled {
                index = (index + 1) % Self.quotes.count
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    /// 제목 글자를 하나씩 만든다. 아직 안 나온 글자는 투명하다. "인생문장"만 가장 굵게(`heroEmphasis`) 쓴다.
    private var typedTitle: AttributedString {
        let full = String(Self.title)
        let range = full.range(of: Self.emphasized).map {
            full.distance(
                from: full.startIndex, to: $0.lowerBound)..<full.distance(from: full.startIndex, to: $0.upperBound)
        }
        var result = AttributedString()
        for (offset, character) in Self.title.enumerated() {
            var piece = AttributedString(String(character))
            piece.foregroundColor = offset < typed ? DSColor.ink : .clear
            if range?.contains(offset) == true {
                piece.font = DSTextStyle.heroEmphasis.font
            }
            result += piece
        }
        return result
    }

    private func quoteView(_ quote: Quote) -> some View {
        VStack(spacing: DSSpacing.s2) {
            Text(verbatim: quote.lines.joined(separator: "\n"))
                .dsTextStyle(.heroBody)
                .foregroundStyle(DSColor.inkSecondary)
            Text(verbatim: quote.source)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkTertiary)
        }
    }
}
