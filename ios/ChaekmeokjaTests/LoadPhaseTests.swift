import Testing

@testable import Chaekmeokja

@Suite
struct LoadPhaseTests {
    @Test(
        "SEO-155 V1 loading·loaded·notFound·failed만 쓰는 화면 모델 7개 → Phase가 LoadPhase와 같은 타입, 네 값이 그대로 들어감 / 대조군: HighlightDetailModel.Phase(deleted)는 LoadPhase가 아님"
    )
    func sharedPhaseIsLoadPhase() {
        let shared: [(name: String, type: Any.Type)] = [
            ("SettingsModel", SettingsModel.Phase.self),
            ("ActionDetailModel", ActionDetailModel.Phase.self),
            ("BookDetailModel", BookDetailModel.Phase.self),
            ("LibraryModel", LibraryModel.Phase.self),
            ("ActionListModel", ActionListModel.Phase.self),
            ("MySentencesModel", MySentencesModel.Phase.self),
            ("SummaryModel", SummaryModel.Phase.self),
        ]
        for model in shared {
            #expect(
                ObjectIdentifier(model.type) == ObjectIdentifier(LoadPhase.self),
                "\(model.name).Phase가 LoadPhase가 아니다"
            )
        }

        // 네 값이 모델의 Phase 이름으로 그대로 쓰인다(테스트의 .loaded·.notFound 줄)
        let phases: [LibraryModel.Phase] = [.loading, .loaded, .notFound, .failed]
        let loadPhases: [LoadPhase] = phases
        #expect(loadPhases == [LoadPhase.loading, LoadPhase.loaded, LoadPhase.notFound, LoadPhase.failed])
        #expect(LoadPhase.loaded != LoadPhase.notFound)

        // 대조군: deleted를 가진 문장 상세는 바꾸지 않는다
        #expect(ObjectIdentifier(HighlightDetailModel.Phase.self) != ObjectIdentifier(LoadPhase.self))
    }
}
