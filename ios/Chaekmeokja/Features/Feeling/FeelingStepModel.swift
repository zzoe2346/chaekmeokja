import APIClient
import DesignSystem
import Foundation
import Observation

/// 울림 장(SEO-275). 되짚어 보기를 마친 뒤, 해보기 제안 전에 방금 확정한 문장마다 한 장씩 빛 기둥으로 울림을 남긴다.
///
/// 기둥을 놓으면 그 단계를 바로 저장하고, 그때부터 감정 칩과 다음 버튼이 보인다. 이미 감상이 있는 문장은 저장된 단계와
/// 칩으로 시작한다. 저장은 문장 상세 "내 감상" 칸과 같은 `FeelingEditor`가 한다(요청 번호로 늦은 응답을 막는다).
/// 끝 장의 다음과 건너뛰기는 마치기 응답이 정한 곳(`next`)으로 간다. 건너뛰면 남은 장은 저장하지 않는다.
@MainActor
@Observable
final class FeelingStepModel {
    /// 방금 확정한 문장 하나.
    struct Item: Identifiable, Equatable {
        let id: String
        let text: String
    }

    private(set) var phase: LoadPhase = .loading
    /// 울림을 남길 문장. 마치기 응답 순서(읽은 순서). 상세를 받지 못한 문장은 뺀다(감상을 덮어쓸 수 있어서).
    private(set) var items: [Item] = []
    /// 지금 장(0부터).
    private(set) var index = 0
    /// 인생문장 순간이 보이는 문장(SEO-277). 기둥을 마지막 단계에 놓고 저장되면 그 문장, "감정 고르기"를 누르면 nil.
    private(set) var lifeMoment: Item?
    /// 인생문장 순간이 나온 횟수. 화면의 `.sensoryFeedback(.success, trigger:)`가 본다.
    private(set) var lifeMomentFeedbackCount = 0

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let highlightIds: [String]
    @ObservationIgnored private let nextStep: ReviewNext
    @ObservationIgnored private let store: DataStore
    @ObservationIgnored private let onRoute: @MainActor (SessionRoute) -> Void
    @ObservationIgnored private let config: @MainActor () -> AppConfig?
    @ObservationIgnored private var didAppear = false
    @ObservationIgnored private var didRoute = false
    /// 문장마다 감상 편집 상태.
    private var editors: [String: FeelingEditor] = [:]
    /// 이 화면에서 기둥을 놓은 문장.
    private var releasedIds: Set<String> = []

    init(
        sessionId: String,
        highlightIds: [String],
        next: ReviewNext,
        store: DataStore,
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        config: @escaping @MainActor () -> AppConfig? = { nil }
    ) {
        self.sessionId = sessionId
        self.highlightIds = highlightIds
        self.nextStep = next
        self.store = store
        self.onRoute = onRoute
        self.config = config
    }

    // MARK: 보이는 값

    var currentItem: Item? { items.indices.contains(index) ? items[index] : nil }

    var editor: FeelingEditor? { currentItem.flatMap { editors[$0.id] } }

    /// 이 장에서 기둥을 놓았거나, 저장된 감상이 있었다. 그때부터 칩과 다음 버튼이 보인다.
    var hasReleased: Bool {
        guard let item = currentItem else { return false }
        return releasedIds.contains(item.id) || store.highlightDetail(id: item.id)?.feeling != nil
    }

    var showsNextButton: Bool { hasReleased }
    var showsEmotions: Bool { hasReleased }

    /// 기둥의 단계. 놓기 전(감상 없음)이면 nil.
    var pillarSelection: Int? { hasReleased ? editor?.value.rating : nil }

    var isLast: Bool { !items.isEmpty && index == items.count - 1 }

    var nextButtonTitle: String {
        String(localized: isLast ? .feelingStepFinish : .feelingStepNext)
    }

    var progressText: String { "\(index + 1) / \(items.count)" }

    var levels: [DSLevelSlider.Level] { FeelingCopy.levels }
    var emotionChoices: [FeelingEmotion] { FeelingEmotion.allCases }

    func isEmotionOn(_ emotion: FeelingEmotion) -> Bool {
        editor?.value.emotions.contains(emotion) ?? false
    }

    /// 놓은 단계 이름. 놓기 전 nil.
    var levelName: String? { level?.name }
    /// 놓은 단계 뜻. 놓기 전 nil.
    var levelMeaning: String? { level?.meaning }

    private var level: DSLevelSlider.Level? {
        guard let rating = pillarSelection, levels.indices.contains(rating - 1) else { return nil }
        return levels[rating - 1]
    }

    // MARK: 불러오기

    /// 화면이 뜰 때. 문장마다 상세(본문, 저장된 감상)를 받는다. 하나도 받지 못하면 장 없이 다음으로 간다.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        var loaded: [Item] = []
        for id in highlightIds {
            guard let detail = try? await store.loadHighlight(id: id) else { continue }
            loaded.append(Item(id: detail.id, text: detail.text))
        }
        let maxLength = config()?.feelingMemoMaxLength
        editors = Dictionary(
            loaded.map { ($0.id, FeelingEditor(highlightId: $0.id, store: store, memoMaxLength: maxLength)) },
            uniquingKeysWith: { first, _ in first })
        items = loaded
        phase = .loaded
        if loaded.isEmpty { finish() }
    }

    // MARK: 동작

    /// 기둥을 놓았다. 놓은 단계를 바로 저장한다.
    /// 마지막 단계(인생문장)면 저장된 뒤 인생문장 순간을 띄운다(SEO-277). 순간이 보일 때는 이미 그 단계가 서버에 있다.
    func release(_ release: DSLightPillar.Release) async {
        guard let item = currentItem, let editor else { return }
        releasedIds.insert(item.id)
        await editor.selectRating(release.after)
        let savedRating = store.highlightDetail(id: item.id)?.feeling?.rating
        // 저장하지 못했고 서버에도 감상이 없으면 놓기 전으로 되돌린다(칩과 다음 버튼을 거둔다). 실패는 띠로 알린다.
        if editor.isErrorPresented, savedRating == nil {
            releasedIds.remove(item.id)
        }
        guard release.after == levels.count, savedRating == release.after, currentItem == item else { return }
        lifeMomentFeedbackCount += 1
        DSMotion.perform { lifeMoment = item }
    }

    /// 인생문장 순간의 "감정 고르기". 같은 장의 칩 화면으로 돌아간다(기둥은 마지막 단계 그대로).
    func closeLifeMoment() {
        guard lifeMoment != nil else { return }
        DSMotion.perform { lifeMoment = nil }
    }

    func toggleEmotion(_ emotion: FeelingEmotion) async {
        guard hasReleased else { return }
        await editor?.toggleEmotion(emotion)
    }

    /// "다음 문장"·"이번 독서 보기". 놓기 전에는 아무 일도 하지 않는다. 저장은 놓을 때와 칩을 누를 때 이미 했다.
    func next() {
        guard !didRoute, hasReleased else { return }
        if index + 1 < items.count {
            DSMotion.perform(DSMotion.gentle) { index += 1 }
        } else {
            finish()
        }
    }

    /// "건너뛰기". 남은 장을 저장하지 않고 다음으로 간다.
    func skip() {
        finish()
    }

    private func finish() {
        guard !didRoute else { return }
        didRoute = true
        onRoute(.after(nextStep, sessionId: sessionId))
    }
}
