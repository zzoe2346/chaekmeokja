import APIClient
import Foundation

/// 서명 주소로 그림을 받는다. 인증 헤더를 붙이지 않는다(토큰이 객체 저장소로 가지 않게).
protocol ImageDataFetching: Sendable {
    func data(from url: URL) async throws -> Data
}

/// 디스크 캐시 없는 `ephemeral` 세션으로 받는다. API 클라이언트(인증 미들웨어)를 쓰지 않는다. (위험: 데이터노출)
struct EphemeralImageFetcher: ImageDataFetching {
    private let session: URLSession

    /// 쿠키·캐시·자격 증명을 두지 않는 설정.
    static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        return configuration
    }

    init(configuration: URLSessionConfiguration = makeConfiguration()) {
        self.session = URLSession(configuration: configuration)
    }

    func data(from url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw PhotoImageError.storage
        }
        return data
    }
}

enum PhotoImageError: Error {
    /// 객체 저장소가 2xx가 아닌 응답을 줬다.
    case storage
}

/// 원본 사진 받기와 메모리 캐시. 파일로 쓰지 않고, 로그아웃에 비운다. (위험: 데이터노출)
@MainActor
final class PhotoImageLoader {
    private let cache = NSCache<NSString, NSData>()
    private var inFlight: [String: Task<Data, any Error>] = [:]
    /// 비울 때마다 오른다. 비운 뒤 늦게 끝난 받기를 캐시에 넣지 않는다.
    private var generation = 0

    private let photosAPI: any PhotosAPI
    private let fetcher: any ImageDataFetching
    private let now: @Sendable () -> Date

    init(
        photosAPI: any PhotosAPI,
        fetcher: any ImageDataFetching,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.photosAPI = photosAPI
        self.fetcher = fetcher
        self.now = now
    }

    /// 캐시에 있으면 바로 돌려준다. 같은 사진을 받는 중이면 그 결과를 같이 기다린다.
    func image(photoId: String) async throws -> Data {
        if let cached = cache.object(forKey: photoId as NSString) {
            return cached as Data
        }
        if let task = inFlight[photoId] {
            return try await task.value
        }
        let photosAPI = photosAPI
        let fetcher = fetcher
        let now = now
        let task = Task<Data, any Error> {
            var signed = try await photosAPI.imageURL(photoId: photoId)
            if signed.expiresAt <= now() {
                // 받기 전에 주소가 만료됐다. 다시 받는다.
                signed = try await photosAPI.imageURL(photoId: photoId)
            }
            // 서명 주소는 여기서만 쓰고 두지 않는다.
            return try await fetcher.data(from: signed.url)
        }
        let started = generation
        inFlight[photoId] = task
        defer {
            if started == generation {
                inFlight[photoId] = nil
            }
        }
        let data = try await task.value
        if started == generation {
            cache.setObject(data as NSData, forKey: photoId as NSString)
        }
        return data
    }

    /// 로그아웃 때. 받은 그림을 모두 버린다.
    func clear() {
        generation += 1
        for task in inFlight.values {
            task.cancel()
        }
        inFlight = [:]
        cache.removeAllObjects()
    }
}

/// 사진 API가 없는 자리(미리 보기, 다른 화면만 보는 테스트).
struct NoPhotosAPI: PhotosAPI {
    func imageURL(photoId: String) async throws -> PhotoImageURL {
        throw APIError.unexpected(status: 0)
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        throw APIError.unexpected(status: 0)
    }
}
