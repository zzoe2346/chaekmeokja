import Foundation
import Testing

@Suite
struct ErrorTextSourceTests {
    private static let offline = "인터넷에 연결되어 있지 않아요"

    @Test(
        "SEO-155 V6 Features/ 아래 .swift(SignIn·Push 폴더와 Shared/ErrorText.swift 빼고) → \"인터넷에 연결되어 있지 않아요\"가 나오는 파일 0개 / 대조군: ErrorText.swift에는 있음, 예외인 SignIn 폴더에도 있음"
    )
    func offlineCopyOnlyInErrorText() throws {
        let features = Self.iosRoot.appendingPathComponent("Chaekmeokja/Features")
        let files = try Self.swiftFiles(under: features)
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var signInHits: [String] = []
        for path in files {
            let source = try String(contentsOfFile: features.appendingPathComponent(path).path, encoding: .utf8)
            guard source.contains(Self.offline) else { continue }
            if path.hasPrefix("SignIn/") {
                signInHits.append(path)
            } else if path.hasPrefix("Push/") || path == "Shared/ErrorText.swift" {
                continue
            } else {
                offenders.append(path)
            }
        }
        #expect(offenders.isEmpty, "ErrorText 밖에서 문구를 직접 적었다: \(offenders)")

        // 대조군: 문구는 ErrorText에 있다
        let errorText = try String(
            contentsOfFile: features.appendingPathComponent("Shared/ErrorText.swift").path,
            encoding: .utf8
        )
        #expect(errorText.contains(Self.offline))

        // 대조군: 예외 목록이 실제로 무언가를 뺀다
        #expect(!signInHits.isEmpty)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `root` 아래 모든 `.swift`의 `root` 기준 경로(예: `SignIn/SignInModel.swift`).
    private static func swiftFiles(under root: URL) throws -> [String] {
        let rootPath = root.resolvingSymlinksInPath().path + "/"
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        var result: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(rootPath) else { continue }
            result.append(String(path.dropFirst(rootPath.count)))
        }
        return result.sorted()
    }
}
