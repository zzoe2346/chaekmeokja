import Foundation
import Testing

@Suite
struct SessionBackgroundTests {
    @Test("SES-03 V13 세션 단계 전환은 흐려짐이고 옆으로 밀기(push, page) 0번")
    func sessionFlowUsesCrossfade() throws {
        let source = try Self.source(of: "Chaekmeokja/Features/Session/SessionFlowView.swift")

        // 막는 것만 센다. 흐려지는 전환을 어떤 글자로 쓰는지(.opacity, DSTransition.fade)는 고정하지 않는다.
        #expect(Self.count(of: ".push(from:", in: source) == 0)
        #expect(Self.count(of: "DSTransition.page", in: source) == 0)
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
