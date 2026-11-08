import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightPhotoTests {
    @Test(
        "MY-03 V20 \"원본\" 누름 → imageURL 1번, 그 주소로 그림 요청 1번, Authorization 헤더 없음. 사진 보기를 닫고 다시 엶 → imageURL 0번 더, 그림 요청 0번 더"
    )
    func openPhotoFetchesOnceWithoutAuthorization() async throws {
        let url = PhotoFixtures.signedURL()
        let bytes = PhotoFixtures.imageBytes()
        PhotoStubURLProtocol.register(url, .data(bytes))
        defer { PhotoStubURLProtocol.unregister(url) }
        let configuration = PhotoStubURLProtocol.configuration()
        #expect(configuration.httpAdditionalHeaders?["Authorization"] == nil)
        let photosAPI = FakePhotosAPI(.success(PhotoFixtures.fresh(url)))
        let harness = PhotoDetailHarness(
            photosAPI: photosAPI,
            fetcher: EphemeralImageFetcher(configuration: configuration)
        )
        await harness.model.onAppear()
        try #require(harness.model.hasPhoto)

        await harness.model.openPhoto()

        #expect(harness.model.isPhotoViewerPresented)
        #expect(harness.model.photoState == .loaded(bytes))
        #expect(photosAPI.photoIds == ["ph_1"])
        let headers = PhotoStubURLProtocol.requestHeaders(for: url)
        #expect(headers.count == 1)
        for requestHeaders in headers {
            let names = requestHeaders.keys.map { $0.lowercased() }
            #expect(!names.contains("authorization"))
        }

        harness.model.closePhoto()
        #expect(!harness.model.isPhotoViewerPresented)
        await harness.model.openPhoto()

        #expect(harness.model.isPhotoViewerPresented)
        #expect(harness.model.photoState == .loaded(bytes))
        #expect(photosAPI.callCount == 1)
        #expect(PhotoStubURLProtocol.requestHeaders(for: url).count == 1)
    }

    @Test(
        "MY-03 V21 그림을 받은 뒤 → 앱 Caches·Application Support에 그 그림 파일 없음, URLCache에 그 응답 없음. AuthEvent.loggedOut 뒤 같은 photoId → imageURL 다시 1번"
    )
    func photoStaysInMemoryAndClearsOnLoggedOut() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let url = PhotoFixtures.signedURL()
        let bytes = PhotoFixtures.imageBytes()
        PhotoStubURLProtocol.register(url, .data(bytes))
        defer { PhotoStubURLProtocol.unregister(url) }
        let configuration = PhotoStubURLProtocol.configuration()
        // AppModel의 로더는 실제 시계를 쓰므로 지금부터 10분 뒤에 끝나는 주소를 준다.
        let photosAPI = FakePhotosAPI(.success(PhotoImageURL(url: url, expiresAt: Date.now.addingTimeInterval(600))))
        let harness = PhotoSignedInHarness(
            defaults: storage.defaults,
            directory: directory.url,
            photosAPI: photosAPI,
            imageFetcher: EphemeralImageFetcher(configuration: configuration)
        )
        await harness.model.start()
        try #require(harness.model.state == .main)

        let first = try await harness.model.photoLoader.image(photoId: "ph_1")

        try #require(first == bytes)
        #expect(photosAPI.callCount == 1)
        #expect(PhotoDiskScan.filesContaining(bytes).isEmpty)
        #expect(URLCache.shared.cachedResponse(for: URLRequest(url: url)) == nil)
        #expect(configuration.urlCache?.cachedResponse(for: URLRequest(url: url)) == nil)

        harness.model.handle(.loggedOut)

        let second = try await harness.model.photoLoader.image(photoId: "ph_1")

        #expect(second == bytes)
        #expect(photosAPI.photoIds == ["ph_1", "ph_1"])
        #expect(PhotoDiskScan.filesContaining(bytes).isEmpty)
    }

    @Test(
        "MY-03 V22 받은 expiresAt이 지금보다 앞, 그림을 아직 안 받음 → 그림 요청 전에 imageURL 1번 더. 대조군: 지나지 않음 → 더 부르지 않음"
    )
    func expiredSignedURLIsFetchedAgainBeforeImage() async throws {
        let now = MySentencesFixtures.now
        let expiredURL = PhotoFixtures.signedURL("old")
        let freshURL = PhotoFixtures.signedURL("new")
        let bytes = PhotoFixtures.imageBytes()
        let log = PhotoCallLog()
        let photosAPI = FakePhotosAPI(
            log: log,
            .success(PhotoFixtures.expired(expiredURL)),
            .success(PhotoFixtures.fresh(freshURL))
        )
        let fetcher = PhotoRecordingFetcher(log: log, .success(bytes))
        let loader = PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { now })

        let image = try await loader.image(photoId: "ph_1")

        #expect(image == bytes)
        #expect(log.all == ["imageURL ph_1", "imageURL ph_1", "fetch \(freshURL.absoluteString)"])
        #expect(fetcher.urls == [freshURL])

        // 대조군: 지나지 않은 주소
        let controlURL = PhotoFixtures.signedURL("control")
        let controlLog = PhotoCallLog()
        let controlAPI = FakePhotosAPI(log: controlLog, .success(PhotoFixtures.fresh(controlURL)))
        let controlFetcher = PhotoRecordingFetcher(log: controlLog, .success(bytes))
        let controlLoader = PhotoImageLoader(photosAPI: controlAPI, fetcher: controlFetcher, now: { now })

        let controlImage = try await controlLoader.image(photoId: "ph_1")

        #expect(controlImage == bytes)
        #expect(controlLog.all == ["imageURL ph_1", "fetch \(controlURL.absoluteString)"])
        #expect(controlAPI.callCount == 1)
    }

    @Test(
        "MY-03 V23 imageURL 409 / 그림 요청 연결 실패 → 사진 보기 \"사진을 불러오지 못했어요\", 다시 해 보기에 성공 → 그림"
    )
    func photoFailureShowsMessageAndRetryLoads() async throws {
        let bytes = PhotoFixtures.imageBytes()

        // imageURL 409 INVALID_STATE
        let stateURL = PhotoFixtures.signedURL("state")
        let conflict = PhotoDetailHarness(
            photosAPI: FakePhotosAPI(.failure(PhotoFixtures.invalidState), .success(PhotoFixtures.fresh(stateURL))),
            fetcher: PhotoRecordingFetcher(.success(bytes))
        )
        await conflict.model.onAppear()
        try #require(conflict.model.hasPhoto)

        await conflict.model.openPhoto()

        #expect(conflict.model.isPhotoViewerPresented)
        #expect(conflict.model.photoState == .failed)
        #expect(conflict.model.photoErrorMessage == "사진을 불러오지 못했어요")

        await conflict.model.retryPhoto()

        #expect(conflict.model.photoState == .loaded(bytes))
        #expect(conflict.model.photoErrorMessage == nil)

        // 그림 요청 연결 실패
        let offlineURL = PhotoFixtures.signedURL("offline")
        let offline = PhotoDetailHarness(
            photosAPI: FakePhotosAPI(.success(PhotoFixtures.fresh(offlineURL))),
            fetcher: PhotoRecordingFetcher(.failure(URLError(.notConnectedToInternet)), .success(bytes))
        )
        await offline.model.onAppear()
        try #require(offline.model.hasPhoto)

        await offline.model.openPhoto()

        #expect(offline.model.isPhotoViewerPresented)
        #expect(offline.model.photoState == .failed)
        #expect(offline.model.photoErrorMessage == "사진을 불러오지 못했어요")

        await offline.model.retryPhoto()

        #expect(offline.model.photoState == .loaded(bytes))
        #expect(offline.model.photoErrorMessage == nil)
    }
}
