import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 로그인 화면(S01)의 설명과 오류 문구를 카탈로그로 옮겼는지 본다(SEO-234).
/// 소스는 주석과 `#if DEBUG` ~ `#endif`(개발용 로그인) 안을 빼고 읽는다.
@Suite
@MainActor
struct SignInCopyTests {
    private static let view = "Chaekmeokja/Features/SignIn/SignInView.swift"
    private static let model = "Chaekmeokja/Features/SignIn/SignInModel.swift"
    private static let tagline = "밑줄과 형광펜은 알아서 찾고\nAI가 추천한 문장 중에서 골라 담아요"
    private static let failed = "로그인하지 못했어요. 다시 해 주세요"
    private static let offline = "인터넷에 연결되어 있지 않아요"

    @Test(
        "SEO-234 V1 카탈로그 signIn.tagline → \"밑줄과 형광펜은 알아서 찾고\\nAI가 추천한 문장 중에서 골라 담아요\", SignInView가 그 키를 씀, SignInView·SignInModel 문자열 글자(주석, #if DEBUG 안 뺌)에 한글 0개. 대조군: DEBUG 안까지 읽으면 한글 글자가 있음"
    )
    func taglineMovedToCatalog() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["signIn.tagline"] == [Self.tagline])

        let symbols = try MovedCopy.symbolValues()
        let view = Self.releaseCode(try MovedCopy.read(Self.view))
        #expect(MovedCopy.usedValues(in: view, symbols: symbols).filter { $0 == Self.tagline }.count == 1)

        var hangul: [String] = []
        for path in [Self.view, Self.model] {
            let code = Self.releaseCode(try MovedCopy.read(path))
            hangul += CopySupport.literals(in: code).map(\.text).filter(CopySupport.hasHangul)
        }
        #expect(hangul.isEmpty, "\(hangul)")

        // 대조군: 같은 읽기로 DEBUG 안까지 보면 개발용 로그인 글자가 잡힌다.
        let fullView = CopySupport.literals(in: try MovedCopy.read(Self.view)).map(\.text)
        #expect(fullView.contains("개발용 로그인"))
    }

    @Test(
        "SEO-234 V2 카탈로그 signIn.failed → \"로그인하지 못했어요. 다시 해 주세요\", SignInModel이 그 키와 ErrorText.offline을 씀 / 로그인 401 → errorMessage 그 문구. 대조군: 로그인 연결 실패 → \"인터넷에 연결되어 있지 않아요\""
    )
    func failureMovedToCatalog() async throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["signIn.failed"] == [Self.failed])

        let symbols = try MovedCopy.symbolValues()
        let model = Self.releaseCode(try MovedCopy.read(Self.model))
        #expect(MovedCopy.usedValues(in: model, symbols: symbols).contains(Self.failed))
        #expect(MovedCopy.count(of: "ErrorText.offline", in: model) >= 1)

        // 서버가 거절
        let rejectStorage = TestDefaults()
        defer { rejectStorage.tearDown() }
        let rejected = SignInHarness(
            loginResults: [.failure(SignInFixtures.providerInvalid)],
            defaults: rejectStorage.defaults
        )
        await rejected.openToSignIn()
        try #require(rejected.model.state == .signIn)
        let rejectedScreen = SignInModel(appModel: rejected.model)

        await rejectedScreen.signIn()

        #expect(rejected.authAPI.loginCallCount == 1)
        #expect(rejectedScreen.errorMessage == "로그인하지 못했어요. 다시 해 주세요")

        // 대조군: 연결 실패
        let offlineStorage = TestDefaults()
        defer { offlineStorage.tearDown() }
        let offline = SignInHarness(
            loginResults: [.failure(APIError.network(.notConnectedToInternet))],
            defaults: offlineStorage.defaults
        )
        await offline.openToSignIn()
        try #require(offline.model.state == .signIn)
        let offlineScreen = SignInModel(appModel: offline.model)

        await offlineScreen.signIn()

        #expect(offline.authAPI.loginCallCount == 1)
        #expect(offlineScreen.errorMessage == "인터넷에 연결되어 있지 않아요")
    }

    // MARK: - 소스 읽기

    /// 주석 줄과 `#if DEBUG` ~ `#endif` 안(그 `#else` 쪽은 남김)을 뺀 코드.
    private static func releaseCode(_ source: String) -> String {
        var skipping: [Bool] = []
        var kept: [String] = []
        for line in MovedCopy.withoutCommentLines(source).components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#if") {
                skipping.append(trimmed == "#if DEBUG")
                continue
            }
            if trimmed.hasPrefix("#else") || trimmed.hasPrefix("#elseif") {
                // `#if DEBUG`의 `#else` 쪽은 출시 코드다.
                if !skipping.isEmpty { skipping[skipping.count - 1] = false }
                continue
            }
            if trimmed.hasPrefix("#endif") {
                _ = skipping.popLast()
                continue
            }
            if !skipping.contains(true) { kept.append(line) }
        }
        return kept.joined(separator: "\n")
    }
}
