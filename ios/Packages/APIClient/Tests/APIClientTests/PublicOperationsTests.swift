import APIClient
import Foundation
import Testing

@Suite
struct PublicOperationsTests {
    /// 이 파일: ios/Packages/APIClient/Tests/APIClientTests/PublicOperationsTests.swift
    private static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // APIClientTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // APIClient
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // ios
        .deletingLastPathComponent()  // 저장소 루트
    private static let source = repoRoot.appending(path: "docs/common/openapi.yaml")

    /// operation 단위(들여쓰기 6칸)의 `operationId:`와 `security: []`를 글자로 읽어 공개 operationId를 모은다.
    private static func publicOperationIDs(in yaml: String) -> Set<String> {
        var ids: Set<String> = []
        var current: String?
        for line in yaml.components(separatedBy: "\n") {
            // 경로(2칸)나 메서드(4칸)가 새로 시작하면 지금 operation을 끝낸다.
            if line.hasPrefix("  ") && !line.hasPrefix("      ") && line.hasSuffix(":") {
                current = nil
            }
            if line.hasPrefix("      operationId:") {
                current = line.replacingOccurrences(of: "      operationId:", with: "")
                    .trimmingCharacters(in: .whitespaces)
            }
            if line.trimmingCharacters(in: .whitespaces) == "security: []", line.hasPrefix("      security:"),
                let current
            {
                ids.insert(current)
            }
        }
        return ids
    }

    @Test("IOS-12 V3 PublicOperations 집합은 openapi.yaml에서 security: []인 operationId 집합과 같다")
    func publicOperationsMatchDocument() throws {
        let yaml = try String(contentsOf: Self.source, encoding: .utf8)
        let documented = Self.publicOperationIDs(in: yaml)

        try #require(!documented.isEmpty)
        #expect(PublicOperations.ids == documented)
    }
}
