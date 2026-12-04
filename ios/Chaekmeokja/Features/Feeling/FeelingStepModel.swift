import APIClient
import DesignSystem
import Foundation
import Observation

/// 울림 장(SEO-275). 되짚어 보기를 마친 뒤, 해보기 제안 전에 방금 확정한 문장마다 한 장씩 빛 기둥으로 울림을 남긴다.
///
/// 기둥을 놓으면 그 단계를 바로 저장하고, 그때부터 감정 칩, 고르지 않아도 되는 한 줄 감상 칸, 다음 버튼이 보인다.
/// 이미 감상이 있는 문장은 저장된 단계와 칩, 글로 시작한다. 한 줄 감상은 입력을 마치거나 장을 넘길 때 저장한다. 저장은 문장 상세 "내 감상" 칸과 같은 `FeelingEditor`가 한다(요청 번호로 늦은 응답을 막는다).
/// 끝 장의 다음과 건너뛰기는 마치기 응답이 정한 곳(`next`)으로 간다. 건너뛰면 남은 장은 저장하지 않는다.
@MainActor
@Observable
final class FeelingStepModel {
    /// 방금 확정한 문장 하나.
    struct Item: Identifiable, Equatable {
        let id: String
        let text: String
    }

    /// 문장 단어 하나와 그 밝기(SEO-284). 기둥을 끌어올린 만큼 앞 단어부터 밝아진다.
    struct Word: Equatable {
        enum Tone: Equatable {
            /// 아직 밝아지지 않음.
            case dim
            /// 밝아짐.
            case lit
            /// 인생문장 단계에서 금빛으로 밝아짐.
            case gold
        }

        let text: String
        let tone: Tone
    }

    /// 아래 빛의 크기(가장 작을 때와, 끝까지 끌어올렸을 때 더해지는 만큼)와 짙기. 시제품 값(SEO-284).
    private static let glowMinScale: Double = 0.35
    private static let glowScaleRange: Double = 1.35
    private static let glowMinOpacity: Double = 0.25
    private static let glowOpacityRange: Double = 0.5

    private(set) var phase: LoadPhase = .loading
    /// 울림을 남길 문장. 마치기 응답 순서(읽은 순서). 상세를 받지 못한 문장은 뺀다(감상을 덮어쓸 수 있어서).
    private(set) var items: [Item] = []
    /// 지금 장(0부터).
    private(set) var index = 0
    /// 마지막 단계(인생문장)를 놓아 저장된 횟수. 화면이 묵직한 떨림을 울린다. 카드 연출은 없다(금색과 떨림만).
    private(set) var lifeFeedbackCount = 0
    /// 인생문장이 아닌 단계를 놓아 저장된 횟수. 화면의 `.sensoryFeedback(.success, trigger:)`가 본다.
    private(set) var releaseFeedbackCount = 0
    /// 끄는 동안 손가락 아래 단계와 채움 비율(SEO-284). 끌지 않을 때는 nil이고, 놓은 단계(`pillarSelection`)를 보인다.
    private var liveLevel: Int?
    private var liveProgress: Double?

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
    /// 한 줄 감상 칸. 칩과 함께 놓은 뒤에 보인다. 쓰지 않아도 다음으로 갈 수 있다.
    var showsMemo: Bool { hasReleased }
    /// 한 줄 감상을 쓰는 중(쓰기 모드). 화면이 칸 포커스로 정한다. 바탕 흐름을 멈추는 데 쓴다.
    var isWriting = false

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

    /// 보이는 단계. 끄는 동안은 손가락 아래 단계, 아니면 놓은 단계. 둘 다 없으면 nil.
    var displayedLevel: Int? { liveLevel ?? pillarSelection }

    /// 기둥 채움 비율(0...1). 끄는 동안은 손가락 높이, 놓은 뒤에는 단계 높이, 안 골랐으면 0.
    var fillProgress: Double {
        if let liveProgress { return liveProgress }
        guard let rating = pillarSelection, !levels.isEmpty else { return 0 }
        return Double(rating) / Double(levels.count)
    }

    /// 아래에서 차오르는 빛의 크기 배율. 채움을 따라 커진다.
    var glowScale: Double { Self.glowMinScale + Self.glowScaleRange * fillProgress }
    /// 아래에서 차오르는 빛의 짙기. 안 골랐으면 0.
    var glowOpacity: Double {
        displayedLevel == nil ? 0 : Self.glowMinOpacity + Self.glowOpacityRange * fillProgress
    }

    /// 보이는 단계가 마지막(인생문장)인지. 단계 이름, 빛, 다음 버튼이 금색이 된다.
    var isLifeLevel: Bool { displayedLevel != nil && displayedLevel == levels.count }

    /// 지금 장 문장의 단어. 채움 비율만큼 앞에서부터 밝아지고(인생문장이면 금빛) 나머지는 흐리다.
    var sentenceWords: [Word] {
        guard let item = currentItem else { return [] }
        let words = item.text.split(separator: " ").map(String.init)
        let lit = Int((Double(words.count) * fillProgress).rounded(.up))
        let litTone: Word.Tone = isLifeLevel ? .gold : .lit
        return words.enumerated().map { offset, word in
            Word(text: word, tone: offset < lit ? litTone : .dim)
        }
    }

    /// 보이는 단계 이름. 끄는 동안 바로 바뀐다. 고르기 전 nil.
    var levelName: String? { level?.name }
    /// 보이는 단계 뜻. 고르기 전 nil.
    var levelMeaning: String? { level?.meaning }

    private var level: DSLevelSlider.Level? {
        guard let rating = displayedLevel, levels.indices.contains(rating - 1) else { return nil }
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

    /// 기둥을 끄는 동안(SEO-284). 손가락 아래 단계와 채움을 보인다. 저장은 놓을 때만 한다. 끄는 중이 아니면 무시한다.
    func track(_ tracking: DSLightPillar.Tracking) {
        guard tracking.isDragging else { return }
        liveLevel = tracking.level
        liveProgress = tracking.progress
    }

    /// 기둥을 놓았다. 놓은 단계를 바로 저장한다.
    /// 마지막 단계(인생문장)가 저장되면 묵직한 떨림(`lifeFeedbackCount`), 그 밖의 단계는 성공 떨림(`releaseFeedbackCount`).
    func release(_ release: DSLightPillar.Release) async {
        guard let item = currentItem, let editor else { return }
        releasedIds.insert(item.id)
        // 끄던 값을 거두고 놓은 단계를 보인다. 같은 순간에 바꿔 이름이 고르기 전으로 깜빡이지 않는다.
        liveLevel = nil
        liveProgress = nil
        await editor.selectRating(release.after)
        let savedRating = store.highlightDetail(id: item.id)?.feeling?.rating
        // 저장하지 못했고 서버에도 감상이 없으면 놓기 전으로 되돌린다(칩과 다음 버튼을 거둔다). 실패는 띠로 알린다.
        if editor.isErrorPresented, savedRating == nil {
            releasedIds.remove(item.id)
        }
        guard savedRating == release.after, currentItem == item else { return }
        if release.after == levels.count {
            lifeFeedbackCount += 1
        } else {
            releaseFeedbackCount += 1
        }
    }

    func toggleEmotion(_ emotion: FeelingEmotion) async {
        guard hasReleased else { return }
        await editor?.toggleEmotion(emotion)
    }

    /// 한 줄 감상 입력. 놓기 전에는 받지 않는다. 보내지는 않는다(`saveMemo`).
    func setMemo(_ text: String) {
        guard hasReleased else { return }
        editor?.setMemo(text)
    }

    /// 한 줄 감상 입력을 마칠 때(포커스가 빠질 때, 앱을 내릴 때). 저장한 글과 같으면 보내지 않는다.
    func saveMemo() async {
        await editor?.saveMemo()
    }

    /// "다음 문장"·"이번 독서 보기". 놓기 전에는 아무 일도 하지 않는다. 단계와 칩은 이미 저장했고,
    /// 쓰던 한 줄 감상은 여기서 보낸다(기다리지 않는다).
    func next() {
        guard !didRoute, hasReleased else { return }
        sendMemo()
        if index + 1 < items.count {
            DSMotion.perform(DSMotion.stage) {
                liveLevel = nil
                liveProgress = nil
                index += 1
            }
        } else {
            finish()
        }
    }

    /// "건너뛰기". 남은 장을 저장하지 않고 다음으로 간다. 이 장에 쓰던 한 줄 감상은 보낸다.
    func skip() {
        guard !didRoute else { return }
        sendMemo()
        finish()
    }

    /// 지금 장에 쓰던 한 줄 감상을 보낸다. 저장은 `FeelingEditor`의 Task가 끝까지 한다.
    private func sendMemo() {
        guard let editor else { return }
        Task { await editor.saveMemo() }
    }

    private func finish() {
        guard !didRoute else { return }
        didRoute = true
        onRoute(.after(nextStep, sessionId: sessionId))
    }
}
