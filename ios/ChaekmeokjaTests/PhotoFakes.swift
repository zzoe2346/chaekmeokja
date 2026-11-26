import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 원본 사진 테스트가 쓰는 가짜와 도우미.

/// 가짜들이 부른 순서를 함께 남기는 기록. 서명 주소 받기는 `imageURL <photoId>`, 그림 받기는 `fetch <주소>`.
final class PhotoCallLog: Sendable {
    private let entries = Mutex<[String]>([])

    var all: [String] {
        entries.withLock { $0 }
    }

    func append(_ entry: String) {
        entries.withLock { $0.append(entry) }
    }
}

/// `GET /photos/{photoId}/image` 가짜. 넣은 결과를 차례로 돌려주고, 하나 남으면 그것을 계속 돌려준다.
final class FakePhotosAPI: PhotosAPI, Sendable {
    private struct State {
        var results: [Result<PhotoImageURL, APIError>]
        var photoIds: [String] = []
    }

    private let state: Mutex<State>
    private let log: PhotoCallLog

    init(log: PhotoCallLog = PhotoCallLog(), _ results: Result<PhotoImageURL, APIError>...) {
        self.state = Mutex(State(results: results))
        self.log = log
    }

    /// `imageURL`이 받은 `photoId`, 받은 순서대로.
    var photoIds: [String] {
        state.withLock { $0.photoIds }
    }

    var callCount: Int {
        state.withLock { $0.photoIds.count }
    }

    func imageURL(photoId: String) async throws -> PhotoImageURL {
        log.append("imageURL \(photoId)")
        let result = state.withLock { state in
            state.photoIds.append(photoId)
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        page
    }
}

/// 그림 받기 가짜. 넣은 결과를 차례로 돌려주고, 하나 남으면 그것을 계속 돌려준다. 받은 주소를 남긴다.
final class PhotoRecordingFetcher: ImageDataFetching, Sendable {
    private struct State {
        var results: [Result<Data, URLError>]
        var urls: [URL] = []
    }

    private let state: Mutex<State>
    private let log: PhotoCallLog

    init(log: PhotoCallLog = PhotoCallLog(), _ results: Result<Data, URLError>...) {
        self.state = Mutex(State(results: results))
        self.log = log
    }

    /// 받은 주소, 받은 순서대로.
    var urls: [URL] {
        state.withLock { $0.urls }
    }

    func data(from url: URL) async throws -> Data {
        log.append("fetch \(url.absoluteString)")
        let result = state.withLock { state in
            state.urls.append(url)
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        return try result.get()
    }
}

/// 객체 저장소 가짜. 등록한 주소에만 답하고, 받은 요청의 헤더를 주소별로 남긴다.
///
/// 응답은 캐시해도 되는 꼴(`Cache-Control: max-age`, `.allowed`)로 준다. 캐시가 켜져 있으면 남게 하려는 것이다.
final class PhotoStubURLProtocol: URLProtocol {
    enum Stub: Sendable {
        case data(Data)
        case failure(URLError.Code)
    }

    private struct State {
        var stubs: [URL: Stub] = [:]
        var headers: [URL: [[String: String]]] = [:]
    }

    private static let state = Mutex(State())

    static func register(_ url: URL, _ stub: Stub) {
        state.withLock { $0.stubs[url] = stub }
    }

    /// 그 주소로 온 요청의 헤더, 온 순서대로.
    static func requestHeaders(for url: URL) -> [[String: String]] {
        state.withLock { $0.headers[url] ?? [] }
    }

    static func unregister(_ url: URL) {
        state.withLock { state in
            state.stubs[url] = nil
            state.headers[url] = nil
        }
    }

    /// 이 가짜를 맨 앞에 둔 `EphemeralImageFetcher` 설정.
    static func configuration() -> URLSessionConfiguration {
        let configuration = EphemeralImageFetcher.makeConfiguration()
        configuration.protocolClasses = [PhotoStubURLProtocol.self] + (configuration.protocolClasses ?? [])
        return configuration
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let url = request.url else { return false }
        return state.withLock { $0.stubs[url] != nil }
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let headers = request.allHTTPHeaderFields ?? [:]
        let stub = Self.state.withLock { state -> Stub? in
            state.headers[url, default: []].append(headers)
            return state.stubs[url]
        }
        switch stub {
        case .data(let data):
            let response = HTTPURLResponse(
                url: url,
                statusCode: 200,
                httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "image/jpeg", "Cache-Control": "public, max-age=3600"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        case .failure(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case nil:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
        }
    }

    override func stopLoading() {}
}

enum PhotoFixtures {
    static let photoId = "ph_1"
    static let invalidState = APIError.server(status: 409, code: "INVALID_STATE", message: "지금은 사진을 볼 수 없어요")

    /// 테스트마다 다른 서명 주소.
    static func signedURL(_ name: String = "ph_1") -> URL {
        URL(string: "https://photos.test/\(UUID().uuidString)/\(name).jpg?X-Amz-Signature=sig\(name)")!
    }

    /// 테스트마다 다른, 다른 파일에 우연히 들어 있을 리 없는 그림 바이트.
    static func imageBytes() -> Data {
        Data("PHOTO-BYTES-\(UUID().uuidString)-\(UUID().uuidString)".utf8)
    }

    /// 고정 시계(`MySentencesFixtures.now`)보다 10분 뒤에 끝나는 서명 주소.
    static func fresh(_ url: URL) -> PhotoImageURL {
        PhotoImageURL(url: url, expiresAt: MySentencesFixtures.now.addingTimeInterval(600))
    }

    /// 고정 시계보다 1분 앞에 끝난 서명 주소.
    static func expired(_ url: URL) -> PhotoImageURL {
        PhotoImageURL(url: url, expiresAt: MySentencesFixtures.now.addingTimeInterval(-60))
    }
}

/// 앱 Caches·Application Support 폴더에서 그 바이트가 든 파일을 찾는다.
enum PhotoDiskScan {
    static func filesContaining(_ bytes: Data) -> [URL] {
        let fileManager = FileManager.default
        let roots =
            fileManager.urls(for: .cachesDirectory, in: .userDomainMask)
            + fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        var found: [URL] = []
        for root in roots {
            guard
                let enumerator = fileManager.enumerator(
                    at: root,
                    includingPropertiesForKeys: [.isRegularFileKey]
                )
            else { continue }
            for case let fileURL as URL in enumerator {
                let isFile = (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile ?? false
                guard isFile, let data = try? Data(contentsOf: fileURL, options: .mappedIfSafe) else { continue }
                if data.range(of: bytes) != nil {
                    found.append(fileURL)
                }
            }
        }
        return found
    }
}

/// 사진 받기를 넘긴 문장 상세 화면 모델 하나. 상세는 `photoId` "ph_1"을 준다. 시계는 `MySentencesFixtures.now`에 고정한다.
@MainActor
struct PhotoDetailHarness {
    let model: HighlightDetailModel
    let photosAPI: FakePhotosAPI
    let loader: PhotoImageLoader

    init(photosAPI: FakePhotosAPI, fetcher: any ImageDataFetching) {
        self.photosAPI = photosAPI
        let now = MySentencesFixtures.now
        let loader = PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { now })
        self.loader = loader
        self.model = HighlightDetailModel(
            id: "hl_1",
            store: DataStore(
                highlightDetailAPI: FakeHighlightDetailAPI(
                    detail: .success(HighlightDetailFixtures.detail(photoId: PhotoFixtures.photoId))
                )
            ),
            openHighlight: { _ in },
            onSelectAction: nil,
            now: { now },
            timeZone: MySentencesFixtures.seoul,
            photoLoader: loader
        )
    }
}

/// 사진 가짜를 넘긴 `AppModel` 하나. `GET /me`는 `userA`, 지금 약관 버전을 준다. 서재 캐시는 임시 폴더에 둔다.
@MainActor
struct PhotoSignedInHarness {
    let model: AppModel

    init(defaults: UserDefaults, directory: URL, photosAPI: FakePhotosAPI, imageFetcher: any ImageDataFetching) {
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: InMemoryTokenStore(tokens: LaunchFixtures.tokens),
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            libraryCache: LibraryCache(directory: directory),
            photosAPI: photosAPI,
            imageFetcher: imageFetcher
        )
    }
}
