import Foundation
import Testing

@Suite
struct SessionBackgroundTests {
    @Test("SES-03 V13 세션 단계 전환은 opacity 1번, 오른쪽 밀기 0번")
    func sessionFlowUsesCrossfade() throws {
        let source = try Self.source(of: "Chaekmeokja/Features/Session/SessionFlowView.swift")

        // git grep과 같은 셈: 소스 글자 그대로 찾는다.
        #expect(Self.count(of: ".transition(.opacity)", in: source) == 1)
        #expect(Self.count(of: ".push(from: .trailing)", in: source) == 0)
    }

    @Test("SES-02 V14 S05·S08은 화면을 채운 DSColor.bg 배경, 대조군 S10·S11도 DSColor.bg")
    func sessionScreensShareBackground() throws {
        let background = ".background(DSColor.bg)"
        let fill = ".frame(maxWidth: .infinity, maxHeight: .infinity)"

        let reading = try Self.source(of: "Chaekmeokja/Features/Reading/ReadingView.swift")
        let review = try Self.source(of: "Chaekmeokja/Features/Review/ReviewView.swift")
        #expect(Self.count(of: background, in: reading) >= 1, "ReadingView에 배경이 없다")
        #expect(Self.count(of: fill, in: reading) >= 1, "ReadingView가 화면을 채우지 않는다")
        #expect(Self.count(of: background, in: review) >= 1, "ReviewView에 배경이 없다")
        #expect(Self.count(of: fill, in: review) >= 1, "ReviewView가 화면을 채우지 않는다")

        // 대조군: 같은 셈이 이미 배경을 깐 S10·S11에서는 잡는다.
        let actionSuggest = try Self.source(of: "Chaekmeokja/Features/ActionSuggest/ActionSuggestView.swift")
        let summary = try Self.source(of: "Chaekmeokja/Features/Summary/SummaryView.swift")
        #expect(Self.count(of: background, in: actionSuggest) >= 1, "ActionSuggestView 대조군")
        #expect(Self.count(of: background, in: summary) >= 1, "SummaryView 대조군")
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 상대 경로의 파일 내용.
    private static func source(of relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let file = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: file, encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
