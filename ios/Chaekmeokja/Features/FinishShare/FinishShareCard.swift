import Foundation

/// 시안 하나가 판에 그리는 글과 숫자. 판(`FinishShareCanvas`)은 이 값만 읽어 그리고, 시간에 따라 보이는 양만 바꾼다.
/// 모두 이번 독서 한 번의 값이다.
struct FinishShareCard: Equatable {
    /// 숫자 칸 하나. "58분" / "읽은 시간".
    struct Stat: Equatable {
        let value: String
        let label: String
    }

    let style: FinishShareStyle
    let bookTitle: String
    let author: String?
    let coverURL: URL?
    let paletteIndex: Int
    /// 판 위 꼬리표. 사용자 현지 날짜로 "12월 7일의 독서", 날짜가 없으면 "오늘의 독서".
    let caption: String
    /// "58분 읽음".
    let readTimeText: String
    /// 고른 문장 본문(너무 길면 잘라 "…"). 이번에 남긴 문장이 없으면 nil.
    let quote: String?
    /// 고른 문장의 울림(1~5). 고르지 않았거나 문장이 없으면 nil.
    let rating: Int?
    /// 문장 자리에 쓰는 글. 문장이 있으면 문장, 없으면 시안마다 책 제목이나 "58분 읽음".
    let focusText: String
    /// 기록 장면 머리 "오늘도 한 쪽 더 읽었어요"(S1).
    let headline: String
    /// 숫자 칸. 읽은 시간, 남긴 문장, 찍은 쪽, 해볼 것 중 0이 아닌 앞의 3개.
    let stats: [Stat]
    /// 끝에 붙는 앱 이름.
    let brand: String
    /// 끝 장면의 검색 안내 "App Store에서 '인생문장' 검색".
    let storeSearch: String

    /// `quoteIndex`는 `data.sentences`(울림이 높은 순) 안의 자리. 넘으면 가장 높은 문장.
    init(style: FinishShareStyle, data: FinishShareData, quoteIndex: Int = 0, timeZone: TimeZone = .current) {
        self.style = style
        bookTitle = data.bookTitle
        author = data.author.flatMap { $0.isEmpty ? nil : $0 }
        coverURL = data.coverURL
        paletteIndex = data.paletteIndex
        caption =
            data.date.map { String(localized: .finishShareCaptionDate(Self.dayText($0, timeZone: timeZone))) }
            ?? String(localized: .finishShareCaptionToday)
        let readTime = ReadTime.text(seconds: data.readSeconds)
        readTimeText = String(localized: .finishShareReadTime(readTime))
        let sentence =
            data.sentences.indices.contains(quoteIndex) ? data.sentences[quoteIndex] : data.sentences.first
        quote = sentence.map { Self.clip($0.text) }
        rating = sentence?.rating.map { min(max($0, 1), 5) }
        focusText = quote ?? (style.fallsBackToReadTime ? readTimeText : data.bookTitle)
        headline = String(localized: .finishShareHeadline)
        var stats = [Stat(value: readTime, label: String(localized: .finishShareStatTime))]
        if data.savedCount > 0 {
            stats.append(
                Stat(
                    value: String(localized: .finishShareCountValue(data.savedCount)),
                    label: String(localized: .finishShareStatSentences)))
        }
        if data.photoCount > 0 {
            stats.append(
                Stat(
                    value: String(localized: .summaryPhotoCount(data.photoCount)),
                    label: String(localized: .finishShareStatPhotos)))
        }
        if !data.actions.isEmpty {
            stats.append(
                Stat(
                    value: String(localized: .finishShareCountValue(data.actions.count)),
                    label: String(localized: .finishShareStatActions)))
        }
        self.stats = Array(stats.prefix(FinishSharePolicy.maxStats))
        brand = String(localized: .homeAppName)
        storeSearch = String(localized: .finishShareStoreSearch(brand))
    }

    /// 사용자 현지 날짜 "12월 7일".
    static func dayText(_ date: Date, timeZone: TimeZone) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        style.timeZone = timeZone
        style.locale = Locale(identifier: "ko_KR")
        return date.formatted(style)
    }

    /// 긴 문장은 `maxQuoteCharacters`에서 잘라 "…"를 붙인다.
    static func clip(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > FinishSharePolicy.maxQuoteCharacters else { return trimmed }
        let cut = trimmed.prefix(FinishSharePolicy.maxQuoteCharacters).trimmingCharacters(in: .whitespaces)
        return cut + "\u{2026}"
    }

    /// 문장이 있는지. 없으면 따옴표와 별을 그리지 않는다.
    var hasQuote: Bool { quote != nil }

    /// 판에 보이는 글 전부. 접근성 설명과 테스트가 쓴다.
    var allText: [String] {
        var texts = [caption, bookTitle]
        if let author { texts.append(author) }
        texts.append(focusText)
        if style == .s1 { texts.append(headline) }
        texts += stats.flatMap { [$0.value, $0.label] }
        texts += [brand, storeSearch]
        return texts
    }
}
