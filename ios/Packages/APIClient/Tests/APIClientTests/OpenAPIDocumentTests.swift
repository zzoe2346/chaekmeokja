import APIClient
import Foundation
import Testing

@Suite
struct OpenAPIDocumentTests {
    /// 이 파일: ios/Packages/APIClient/Tests/APIClientTests/OpenAPIDocumentTests.swift
    private static let packageRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // APIClientTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()  // APIClient
    private static let repoRoot =
        packageRoot
        .deletingLastPathComponent()  // Packages
        .deletingLastPathComponent()  // ios
        .deletingLastPathComponent()  // 저장소 루트
    private static let packageCopy = packageRoot.appending(path: "Sources/APIClient/openapi.yaml")
    private static let source = repoRoot.appending(path: "docs/common/openapi.yaml")

    @Test("IOS-11 V1 패키지 사본과 docs/common/openapi.yaml은 바이트가 같고, 한 줄 바꾼 사본은 다르다고 sync_openapi.sh를 알린다")
    func packageCopyMatchesSource() throws {
        #expect(FileManager.default.fileExists(atPath: Self.packageCopy.path))
        #expect(FileManager.default.fileExists(atPath: Self.source.path))

        #expect(OpenAPIDocument.compare(packageCopy: Self.packageCopy, source: Self.source) == nil)

        // 대조군: 원본에서 한 줄만 바꾼 임시 사본
        let original = try String(contentsOf: Self.source, encoding: .utf8)
        var lines = original.components(separatedBy: "\n")
        try #require(lines.count > 3)
        lines[2] += " changed"
        let changed = FileManager.default.temporaryDirectory
            .appending(path: "openapi-\(UUID().uuidString).yaml")
        try lines.joined(separator: "\n").write(to: changed, atomically: true, encoding: .utf8)
        defer { try? FileManager.default.removeItem(at: changed) }

        let message = try #require(OpenAPIDocument.compare(packageCopy: changed, source: Self.source))
        #expect(message.contains("sync_openapi.sh"))
    }
}
