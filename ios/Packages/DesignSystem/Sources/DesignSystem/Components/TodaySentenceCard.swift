import SwiftUI

/// 홈 오늘의 문장 카드. 문장 탭 쇼츠 장과 같은 책 색 면에 큰 본명조 문장(따옴표 없음), 울림·한 줄 감상,
/// 표지와 출처·남긴 날 줄. 모서리 xl, 안쪽 s5. 카드 전체가 버튼 하나다.
/// 책을 모르면(서재 응답에 책 id가 없고 문장 상세도 아직 못 받음) 책 색 대신 `brand-tint-strong` 면에 표지 없이 그린다.
public struct TodaySentenceCard: View {
    /// 카드 아래 줄의 책.
    public struct Book: Equatable, Sendable {
        public let title: String
        /// 바탕과 표지 색(`BookCoverPalette`). 책마다 늘 같다.
        public let paletteIndex: Int
        public let coverURL: URL?

        public init(title: String, paletteIndex: Int, coverURL: URL? = nil) {
            self.title = title
            self.paletteIndex = paletteIndex
            self.coverURL = coverURL
        }
    }

    /// 면 색.
    public enum Background: Equatable {
        /// 책 색(`BookCoverPalette.heroTint`). 쇼츠 장과 같다.
        case book(paletteIndex: Int)
        /// 책을 모를 때.
        case token(DSColorToken)
    }

    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        /// 카드 안 제목. 넘기지 않으면 없다.
        public let title: String?
        public let background: Background
        public let cornerRadius: CGFloat
        public let padding: CGFloat
        /// 문장. 따옴표를 붙이지 않는다(쇼츠 장과 같다).
        public let text: String
        public let style: SentenceStyle
        /// 긴 문장만 줄 수를 자른다(서재 카드 규칙, `SentenceLength.lineLimit`).
        public let lineLimit: Int?
        /// 표지를 그리면 그 책.
        public let book: Book?
    }

    let title: String?
    let text: String
    let source: String
    let dateText: String?
    let book: Book?
    let feeling: FeelingLine.Content?
    let note: String?
    let accessibilityLabel: String
    let accessibilityHint: String
    let action: @MainActor () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    public init(
        title: String? = nil,
        text: String,
        source: String,
        dateText: String? = nil,
        book: Book? = nil,
        feeling: FeelingLine.Content? = nil,
        note: String? = nil,
        accessibilityLabel: String,
        accessibilityHint: String,
        action: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.text = text
        self.source = source
        self.dateText = dateText
        self.book = book
        self.feeling = feeling
        self.note = note
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
        self.action = action
    }

    public func parts(isAccessibilitySize: Bool) -> Parts {
        let tier = SentenceLength.tier(text)
        return Parts(
            title: title,
            background: book.map { .book(paletteIndex: $0.paletteIndex) } ?? .token(.brandTintStrong),
            cornerRadius: DSRadius.xl,
            padding: DSSpacing.s5,
            text: text,
            style: tier.style,
            lineLimit: SentenceLength.lineLimit(
                placement: .library, tier: tier, isAccessibilitySize: isAccessibilitySize),
            book: book
        )
    }

    public var body: some View {
        let parts = parts(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize)
        let colors = Colors(parts.background)
        Button(action: action) {
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                if let title = parts.title {
                    Text(title)
                        .dsTextStyle(.sectionTitle)
                        .foregroundStyle(colors.inkSecondary)
                }
                Text(parts.text)
                    .sentenceStyle(parts.style)
                    .foregroundStyle(colors.ink)
                    .multilineTextAlignment(.leading)
                    .lineLimit(parts.lineLimit)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let feeling {
                    FeelingLine(feeling)
                }
                if let note {
                    Text(note)
                        .sentenceStyle(.sentenceMuted)
                        .foregroundStyle(colors.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                sourceLine(parts: parts, colors: colors)
                    .padding(.top, DSSpacing.s1)
            }
            .padding(parts.padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                surface(parts.background, colors: colors)
                    .clipShape(.rect(cornerRadius: parts.cornerRadius))
            }
            .dsCardShadow()
            .contentShape(.rect(cornerRadius: parts.cornerRadius))
        }
        .dsPressable()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityHint(accessibilityHint)
        .accessibilityAddTraits(.isButton)
    }

    /// 작은 표지, 그 옆에 출처(책, 쪽)와 아래 남긴 날, 끝에 꺾쇠.
    private func sourceLine(parts: Parts, colors: Colors) -> some View {
        HStack(alignment: .center, spacing: DSSpacing.s3) {
            if let book = parts.book {
                BookCover(.s, title: book.title, paletteIndex: book.paletteIndex, imageURL: book.coverURL)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(source)
                    .dsTextStyle(.body)
                    .foregroundStyle(colors.ink)
                    .lineLimit(1)
                if let dateText {
                    Text(dateText)
                        .dsTextStyle(.meta)
                        .foregroundStyle(colors.inkSecondary)
                }
            }
            Spacer(minLength: DSSpacing.s2)
            Image(systemName: "chevron.right")
                .dsTextStyle(.note)
                .foregroundStyle(colors.inkSecondary)
        }
    }

    /// 면. 책 색이면 `BookCoverPalette.heroBackground`(쇼츠 장과 같다).
    @ViewBuilder
    private func surface(_ background: Background, colors: Colors) -> some View {
        switch background {
        case .book(let index): BookCoverPalette.heroBackground(at: index)
        case .token: colors.background
        }
    }

    private struct Colors {
        let background: Color
        let ink: Color
        let inkSecondary: Color

        init(_ background: Background) {
            switch background {
            case .book(let index):
                self.background = BookCoverPalette.heroTint(at: index)
                ink = BookCoverPalette.heroInk(at: index)
                inkSecondary = BookCoverPalette.heroInkSecondary(at: index)
            case .token(let token):
                self.background = token.color
                ink = DSColor.ink
                inkSecondary = DSColor.brand
            }
        }
    }
}
