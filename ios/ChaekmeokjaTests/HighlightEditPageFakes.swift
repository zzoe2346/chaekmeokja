import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 문장 고치기 시트의 쪽수 줄(SEO-233) 테스트가 쓰는 가짜와 도우미.

/// `PATCH /photos/{photoId}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdFirst`이면 첫 `changePageNumber`가 `release()`를 부를 때까지 끝나지 않는다.
/// `arrival()`은 첫 호출이 닿으면 돌아온다.
final class EditPagePhotosAPI: PhotosAPI, Sendable {
    private struct State {
        var results: [Result<Int?, APIError>]
        var calls: [PageDeletePageCall] = []
        var released: Bool
        var held: CheckedContinuation<Void, Never>?
        var arrivalWaiter: CheckedContinuation<Void, Never>?
    }

    private static let missing = APIError.server(status: 500, code: "INTERNAL", message: "넣은 결과가 없어요")

    private let state: Mutex<State>

    init(results: [Result<Int?, APIError>], holdFirst: Bool = false) {
        self.state = Mutex(State(results: results, released: !holdFirst))
    }

    /// `changePageNumber`가 받은 호출, 받은 순서대로.
    var calls: [PageDeletePageCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 첫 `changePageNumber`가 닿을 때까지 기다린다.
    func arrival() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrived = state.withLock { state in
                if !state.calls.isEmpty { return true }
                state.arrivalWaiter = continuation
                return false
            }
            if arrived { continuation.resume() }
        }
    }

    /// 멈춰 둔 첫 `changePageNumber`를 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func imageURL(photoId: String) async throws -> PhotoImageURL {
        throw APIError.server(status: 500, code: "INTERNAL", message: "이 테스트에서 쓰지 않아요")
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        let (result, waiter) = state.withLock { state in
            state.calls.append(PageDeletePageCall(photoId: photoId, page: page))
            let waiter = state.arrivalWaiter
            state.arrivalWaiter = nil
            if state.results.isEmpty {
                return (Result<Int?, APIError>.failure(Self.missing), waiter)
            }
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (result, waiter)
        }
        waiter?.resume()
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let resumeNow = state.withLock { state in
                if state.released { return true }
                state.held = continuation
                return false
            }
            if resumeNow { continuation.resume() }
        }
        return try result.get()
    }
}

/// 상세를 불러 둔 문장 상세 화면 모델 하나와 문장 고치기·쪽수 가짜.
@MainActor
struct EditPageHarness {
    let model: HighlightDetailModel
    let detailAPI: FakeHighlightDetailAPI
    let editAPI: EditFakeHighlightAPI
    let photosAPI: EditPagePhotosAPI

    init(
        detail: HighlightDetail,
        editAPI: EditFakeHighlightAPI = EditFakeHighlightAPI(),
        photosAPI: EditPagePhotosAPI = EditPagePhotosAPI(results: [])
    ) {
        let detailAPI = FakeHighlightDetailAPI(detail: .success(detail))
        self.detailAPI = detailAPI
        self.editAPI = editAPI
        self.photosAPI = photosAPI
        let now = MySentencesFixtures.now
        self.model = HighlightDetailModel(
            id: detail.id,
            store: DataStore(highlightDetailAPI: detailAPI, highlightEditAPI: editAPI),
            now: { now },
            timeZone: MySentencesFixtures.seoul,
            editMaxLength: 2000,
            photosAPI: photosAPI
        )
    }
}
