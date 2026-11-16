import Foundation
import Testing

@Suite
struct LaunchScreensSourceTests {
    @Test(
        "IOS-17 V9 LaunchFailedView.swift 소스 → 연결하지 못했어요, 잠시 뒤에 다시 해 주세요, 다시 해 보기 각 1번, 인터넷에 연결되어 있지 않아요 0번"
    )
    func launchFailedCopyDoesNotBlameInternet() throws {
        let source = try Self.source(at: "Chaekmeokja/Features/Launch/LaunchFailedView.swift")
        #expect(Self.count(of: "\"연결하지 못했어요\"", in: source) == 1)
        #expect(Self.count(of: "\"잠시 뒤에 다시 해 주세요\"", in: source) == 1)
        #expect(Self.count(of: "\"다시 해 보기\"", in: source) == 1)
        #expect(Self.count(of: "인터넷에 연결되어 있지 않아요", in: source) == 0)
    }

    @Test(
        "IOS-29 V10 시작 확인 중 → RootView는 LaunchingView( 1번·ProgressView() 0번, LaunchingView는 LaunchBackground·LaunchLogo·ProgressView( 각 1번, ignoresSafeArea·overlay(/offset( 있음, 스피너가 그림과 같은 스택에 없음 / 대조군: Info.plist UILaunchScreen은 LaunchBackground·LaunchLogo"
    )
    func launchingViewMatchesLaunchScreen() throws {
        // RootView: .launching이 LaunchingView를 그린다
        let root = try Self.source(at: "Chaekmeokja/App/RootView.swift")
        #expect(Self.count(of: "LaunchingView(", in: root) == 1)
        #expect(Self.count(of: "ProgressView()", in: root) == 0)
        let launchingCase = try #require(Self.caseBody(of: "case .launching:", in: root))
        #expect(Self.count(of: "LaunchingView(", in: launchingCase) == 1)

        // LaunchingView: 시작 화면과 같은 바탕과 그림, 작은 스피너
        let view = try Self.source(at: "Chaekmeokja/Features/Launch/LaunchingView.swift")
        #expect(Self.count(of: "\"LaunchBackground\"", in: view) == 1)
        #expect(Self.count(of: "\"LaunchLogo\"", in: view) == 1)
        #expect(Self.count(of: "ProgressView(", in: view) == 1)
        #expect(Self.count(of: "ignoresSafeArea", in: view) >= 1)
        #expect(Self.count(of: "overlay(", in: view) + Self.count(of: "offset(", in: view) >= 1)

        // 스피너가 그림과 같은 VStack·HStack 안에 있으면 그림 자리를 민다
        var sharedStacks: [String] = []
        for keyword in ["VStack", "HStack"] {
            for block in Self.blocks(after: keyword, in: view)
            where block.contains("ProgressView(") && block.contains("Image(\"LaunchLogo\")") {
                sharedStacks.append(keyword)
            }
        }
        #expect(sharedStacks.isEmpty, "ProgressView가 LaunchLogo와 같은 스택 안에 있다: \(sharedStacks)")

        // 대조군: 시작 화면(Info.plist UILaunchScreen)의 색과 그림 이름
        let plistURL = Self.iosRoot.appendingPathComponent("Config/Info.plist")
        // Info.plist는 Xcode 전처리를 거친다: `#if`·`#endif` 같은 전처리 줄을 빼고 읽는다
        let plistText = try String(contentsOf: plistURL, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
            .joined(separator: "\n")
        let plistData = Data(plistText.utf8)
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        )
        let launchScreen = try #require(plist["UILaunchScreen"] as? [String: Any])
        #expect(launchScreen["UIColorName"] as? String == "LaunchBackground")
        #expect(launchScreen["UIImageName"] as? String == "LaunchLogo")
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 `path` 파일 하나. 주석 줄(앞 공백 뒤 `//`)은 뺀다.
    private static func source(at path: String) throws -> String {
        let url = iosRoot.appendingPathComponent(path)
        let source = try String(contentsOf: url, encoding: .utf8)
        return source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `label`(예: `case .launching:`) 뒤부터 다음 `case `나 `default:` 앞까지.
    private static func caseBody(of label: String, in source: String) -> String? {
        guard let start = source.range(of: label) else { return nil }
        let rest = source[start.upperBound...]
        let ends = ["case ", "default:"].compactMap { rest.range(of: $0)?.lowerBound }
        let end = ends.min() ?? rest.endIndex
        return String(rest[..<end])
    }

    /// `keyword`가 나올 때마다, 그 뒤 첫 `{`부터 짝이 맞는 `}`까지의 블록.
    private static func blocks(after keyword: String, in source: String) -> [String] {
        var result: [String] = []
        var searchStart = source.startIndex
        while let found = source.range(of: keyword, range: searchStart..<source.endIndex) {
            searchStart = found.upperBound
            guard let open = source[found.upperBound...].firstIndex(of: "{") else { continue }
            if let block = matchingBlock(from: open, in: source) {
                result.append(block)
            }
        }
        return result
    }

    /// `open`의 `{`부터 짝이 맞는 `}`까지.
    private static func matchingBlock(from open: String.Index, in source: String) -> String? {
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
