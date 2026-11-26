import APIClient
import Foundation

@testable import Chaekmeokja

/// 해보기 상세 테스트가 쓰는 도우미.

/// 해보기 상세 화면 모델이 넘긴 값을 남긴다(쌓은 경로, 지운 해보기 `id`).
@MainActor
final class ActionDetailRecorder {
    var routes: [AppRoute] = []
    var deletedIDs: [String] = []
}

enum ActionDetailFixtures {
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "해보기를 찾을 수 없어요")
    static let validation = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "해보기는 5자까지 쓸 수 있어요")
    static let utc = TimeZone(identifier: "UTC")!
}

/// 가짜를 넘긴 해보기 상세 화면 모델 하나. 시계는 기본으로 2026-11-08 10:00(Asia/Seoul)에 고정한다.
///
/// `openRoute`·`onDeleted`를 주지 않으면 `recorder`에 남긴다. 주면 남긴 뒤 그것도 부른다.
@MainActor
struct ActionDetailHarness {
    let model: ActionDetailModel
    let actionsAPI: FakeActionsAPI
    let recorder: ActionDetailRecorder

    init(
        id: String = "act_1",
        actionsAPI: FakeActionsAPI,
        contentMaxLength: Int? = nil,
        now: Date = ActionListFixtures.now,
        timeZone: TimeZone = ActionListFixtures.seoul,
        openRoute: (@MainActor (AppRoute) -> Void)? = nil,
        onDeleted: (@MainActor (String) -> Void)? = nil
    ) {
        self.actionsAPI = actionsAPI
        let recorder = ActionDetailRecorder()
        self.recorder = recorder
        self.model = ActionDetailModel(
            id: id,
            store: DataStore(actionsAPI: actionsAPI),
            contentMaxLength: contentMaxLength,
            openRoute: { route in
                recorder.routes.append(route)
                openRoute?(route)
            },
            onDeleted: { deletedID in
                recorder.deletedIDs.append(deletedID)
                onDeleted?(deletedID)
            },
            now: { now },
            timeZone: timeZone
        )
    }

    /// `PATCH /actions/{id}`가 `count`번 가짜에 닿을 때까지 기다린다.
    func waitForUpdateCalls(_ count: Int) async {
        var tries = 0
        while actionsAPI.updateCalls.count < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 다른 작업이 돌 틈을 준다.
    func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
