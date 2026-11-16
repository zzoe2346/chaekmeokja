import Foundation
import Testing

@Suite
struct LaunchTimeoutSourceTests {
    @Test(
        "IOS-17 V7 제한 시간은 시작 요청에만: 앱 소스에서 LaunchTimeout이 App/AppModel.swift와 App/LaunchTimeout.swift 밖에 0번 / APIService.live는 URLSessionTransport()를 그대로 쓴다"
    )
    func timeoutOnlyWrapsLaunchRequests() throws {
        let allowed: Set<String> = ["App/AppModel.swift", "App/LaunchTimeout.swift"]
        let sources = try Self.appSources()
        try #require(sources.count > 10, "앱 소스를 훑지 못했다")

        var outside: [String: Int] = [:]
        for (path, source) in sources where !allowed.contains(path) {
            let found = Self.count(of: "LaunchTimeout", in: source)
            if found > 0 {
                outside[path] = found
            }
        }
        #expect(outside.isEmpty, "LaunchTimeout이 시작 요청 밖에 있다: \(outside)")

        // 대조군: 같은 방식으로 세면 AppModel.swift에서는 찾는다
        let appModel = try #require(sources["App/AppModel.swift"])
        #expect(Self.count(of: "LaunchTimeout", in: appModel) >= 1)

        // APIService.live는 기본 전송(기본 제한 시간)을 그대로 쓴다
        let service = try Self.source(
            at: "Packages/APIClient/Sources/APIClient/APIService.swift"
        )
        let live = try #require(Self.body(of: "static func live(", in: service))
        #expect(Self.count(of: "transport: URLSessionTransport())", in: live) == 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// 앱 소스(`Chaekmeokja/`)의 `.swift` 파일 모두. 키는 `Chaekmeokja/` 아래 경로(`App/AppModel.swift`), 주석 줄은 뺀다.
    private static func appSources() throws -> [String: String] {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let prefix = directory.standardizedFileURL.path + "/"
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        var sources: [String: String] = [:]
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let path = url.standardizedFileURL.path
            let relative = path.hasPrefix(prefix) ? String(path.dropFirst(prefix.count)) : path
            sources[relative] = try withoutComments(String(contentsOf: url, encoding: .utf8))
        }
        return sources
    }

    /// `ios/` 아래 `path` 파일 하나. 주석 줄은 뺀다.
    private static func source(at path: String) throws -> String {
        let url = iosRoot.appendingPathComponent(path)
        return try withoutComments(String(contentsOf: url, encoding: .utf8))
    }

    /// 주석 줄(앞 공백 뒤 `//`)을 뺀다.
    private static func withoutComments(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `signature`로 시작하는 함수의 본문(첫 `{`부터 짝이 맞는 `}`까지).
    private static func body(of signature: String, in source: String) -> String? {
        guard let start = source.range(of: signature) else { return nil }
        guard let open = source[start.upperBound...].firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = open
        while index < source.endIndex {
            switch source[index] {
            case "{": depth += 1
            case "}":
                depth -= 1
                if depth == 0 {
                    return String(source[open...index])
                }
            default: break
            }
            index = source.index(after: index)
        }
        return nil
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
