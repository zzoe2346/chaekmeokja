import Foundation
import Testing

/// 상태 컴포넌트(SEO-171) 소스 검사 도우미. `StateViewsSourceTests`와 옛 빈 상태 테스트(SEO-161 V33)가 같이 쓴다.
enum StateViewsSupport {
    static let features = "Chaekmeokja/Features/"

    /// 주석 줄을 뺀 소스에서 앞이 식별자 글자가 아닌 `ContentUnavailableView` 수(호출, `.search` 같은 쓰임 모두).
    static func contentUnavailableUses(in source: String) -> Int {
        MovedCopy.standaloneRanges(of: "ContentUnavailableView", in: MovedCopy.withoutCommentLines(source)).count
    }

    /// `Features/` 아래 파일 가운데 `ContentUnavailableView`를 직접 쓰는 파일(`ios/` 기준 경로)과 검사한 파일 수.
    static func featuresUsingContentUnavailable() throws -> (checked: [String], offenders: [String]) {
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features")
        var offenders: [String] = []
        for file in files where contentUnavailableUses(in: try MovedCopy.read(file)) > 0 {
            offenders.append(file)
        }
        return (files, offenders)
    }

    /// 주석 줄을 뺀 소스에서 `name(` 호출 수. 앞이 식별자 글자인 이름(`MyLoadFailedState(`)은 세지 않는다.
    static func callCount(of name: String, in source: String) -> Int {
        MovedCopy.standaloneRanges(of: "\(name)(", in: MovedCopy.withoutCommentLines(source)).count
    }

    /// `ErrorText.retry`를 쓴 수. `ErrorText.retryLater`처럼 뒤에 식별자 글자가 이어지면 세지 않는다.
    static func retryButtonUses(in source: String) -> Int {
        let code = MovedCopy.withoutCommentLines(source)
        let needle = "ErrorText.retry"
        var count = 0
        var searchStart = code.startIndex
        while let range = code.range(of: needle, range: searchStart..<code.endIndex) {
            searchStart = range.upperBound
            if range.upperBound < code.endIndex {
                let next = code[range.upperBound]
                if next.isLetter || next.isNumber || next == "_" { continue }
            }
            count += 1
        }
        return count
    }

    /// `needle` 앞의 가장 가까운 `DSEmptyState` 또는 `ContentUnavailableView`부터 그 식 끝까지.
    /// 식이 `needle`을 담지 않으면 실패한다. SEO-171 뒤 빈 상태는 `DSEmptyState`로 그린다.
    static func emptyStateExpression(containing needle: String, in source: String) throws -> String {
        let needleRange = try #require(source.range(of: needle), "\(needle) 없음")
        let before = source[..<needleRange.lowerBound]
        let starts = ["DSEmptyState", "ContentUnavailableView"].compactMap {
            before.range(of: $0, options: .backwards)?.lowerBound
        }
        let start = try #require(starts.max(), "\(needle) 앞에 DSEmptyState·ContentUnavailableView 없음")
        let expression = MovedCopy.viewExpression(from: start, in: source)
        try #require(expression.contains(needle), "\(needle)이 빈 상태 식 밖에 있음")
        return expression
    }
}
