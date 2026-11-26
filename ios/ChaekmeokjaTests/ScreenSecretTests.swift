import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ScreenSecretTests {
    /// 글자 하나에 비밀 값이 들어 있으면 그 값을 돌려준다.
    private static func leaked(_ secrets: [String], in texts: [String]) -> [String] {
        secrets.filter { secret in texts.contains { $0.contains(secret) } }
    }

    @Test(
        "LIB-01 V34 V7, V15, V25 시나리오 뒤 화면 모델 상태와 오류 값의 String(describing:) → 토큰, authorizationCode, nonce 원래 값을 포함하지 않는다"
    )
    func screenStateHasNoSecrets() async throws {
        var texts: [String] = []

        // V7: 로그인 성공
        let signInStorage = TestDefaults()
        defer { signInStorage.tearDown() }
        let signIn = SignInHarness(defaults: signInStorage.defaults)
        await signIn.openToSignIn()
        try #require(signIn.model.state == .signIn)
        let signInScreen = SignInModel(appModel: signIn.model)
        await signInScreen.signIn()
        try #require(signIn.model.state == .main)
        texts.append(String(describing: signIn.model.state))
        texts.append(String(describing: signIn.model.config))
        texts.append(String(describing: signInScreen.errorMessage))
        texts.append(String(describing: signIn.model))
        texts.append(String(describing: signInScreen))

        // V7: 로그인 거절(오류 값)
        let rejectStorage = TestDefaults()
        defer { rejectStorage.tearDown() }
        let rejected = SignInHarness(
            loginResults: [.failure(SignInFixtures.providerInvalid)],
            defaults: rejectStorage.defaults
        )
        await rejected.openToSignIn()
        try #require(rejected.model.state == .signIn)
        do {
            try await rejected.model.signIn()
        } catch {
            texts.append(String(describing: error))
        }
        let rejectedScreen = SignInModel(appModel: rejected.model)
        await rejectedScreen.signIn()
        texts.append(String(describing: rejected.model.state))
        texts.append(String(describing: rejectedScreen.errorMessage))

        let credentials = signIn.authAPI.credentials + rejected.authAPI.credentials
        try #require(credentials.count >= 2)

        // V15: 서재를 불러온 뒤 loggedOut
        let logoutStorage = TestDefaults()
        defer { logoutStorage.tearDown() }
        let logoutDirectory = TestDirectory()
        defer { logoutDirectory.tearDown() }
        let signedIn = SignedInLibraryHarness(defaults: logoutStorage.defaults, directory: logoutDirectory.url)
        await signedIn.model.start()
        try #require(signedIn.model.state == .main)
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            cache: signedIn.cache,
            userID: LibraryFixtures.userA,
            store: signedIn.model.dataStore
        )
        await library.onAppear()
        signedIn.model.handle(.loggedOut)
        try #require(signedIn.model.state == .signIn)
        texts.append(String(describing: signedIn.model.state))
        texts.append(String(describing: signedIn.model))
        texts.append(String(describing: library.phase))
        texts.append(String(describing: library.library))
        texts.append(String(describing: AuthEvent.loggedOut))

        // V25: 연결 실패, 캐시 있음 / 500
        let offlineDirectory = TestDirectory()
        defer { offlineDirectory.tearDown() }
        LibraryCache(directory: offlineDirectory.url).save(LibraryFixtures.full(), userID: LibraryFixtures.userA)
        let offline = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline), .failure(LibraryFixtures.serverError)),
            directory: offlineDirectory.url
        )
        await offline.model.onAppear()
        try #require(offline.model.isOffline)
        texts.append(String(describing: offline.model.phase))
        texts.append(String(describing: offline.model.library))
        texts.append(String(describing: offline.model.offlineBanner))
        texts.append(String(describing: offline.model))
        texts.append(String(describing: LibraryFixtures.offline))
        await offline.model.refresh()
        texts.append(String(describing: offline.model.phase))
        texts.append(String(describing: LibraryFixtures.serverError))
        let cacheFile = offline.cache.fileURL(userID: LibraryFixtures.userA)
        texts.append(String(decoding: try Data(contentsOf: cacheFile), as: UTF8.self))

        let secrets =
            [
                SignInFixtures.tokens.accessToken,
                SignInFixtures.tokens.refreshToken,
                LaunchFixtures.tokens.accessToken,
                LaunchFixtures.tokens.refreshToken,
                SignInFixtures.authorization.identityToken,
                SignInFixtures.authorization.authorizationCode,
            ] + credentials.map(\.nonce)

        #expect(Self.leaked(secrets, in: texts).isEmpty)
    }
}
