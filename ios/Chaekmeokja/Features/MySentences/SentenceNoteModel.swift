import APIClient
import Foundation
import Observation

/// 문장 탭 쇼츠의 감상 버튼이 여는 감상 시트의 화면 상태. 울림과 한 줄 감상을 고르고 "저장"에서 한 번에 보낸다.
///
/// 문장 상세의 `FeelingEditor`와 달리 울림을 고르지 않으면 비운 채(`rating: null`) 보낸다. 한 줄 감상만 써도
/// 고르지 않은 울림("스쳐 감")이 생기지 않는다. 감정은 여기서 고르지 않고 저장한 값을 그대로 보낸다.
/// 저장이 감상을 통째로 덮으므로, 문장 상세를 받기 전에는 쓰게 하지 않는다.
@MainActor
@Observable
final class SentenceNoteModel {
    let id: String
    /// 한 줄 감상 상한(코드 포인트, `GET /app-config`의 `feelingMemoMaxLength`). 받지 못했으면 nil이고 앱이 막지 않는다.
    let memoMaxLength: Int?
    private(set) var phase: LoadPhase
    private(set) var isSaving = false
    /// 저장 실패 문구. 입력 칸 아래 한 줄.
    private(set) var saveError: String?

    /// 화면에서 바꾼 울림. nil이면 저장한 값.
    private var draftRating: Int?
    /// 화면에서 바꾼 한 줄 감상. nil이면 저장한 값.
    private var draftMemo: String?

    private let store: DataStore

    init(id: String, store: DataStore, memoMaxLength: Int?) {
        self.id = id
        self.store = store
        self.memoMaxLength = memoMaxLength
        self.phase = store.highlightDetail(id: id) == nil ? .loading : .loaded
    }

    private var saved: HighlightFeeling? { store.highlightDetail(id: id)?.feeling }

    /// 시트 머리에 보이는 문장.
    var sentence: String { store.highlight(id: id)?.text ?? "" }

    /// 저장한 한 줄 감상이 있으면 "감상 고치기", 없으면 "감상 쓰기". 쇼츠의 감상 버튼과 같은 기준.
    var hasSavedNote: Bool { !(saved?.memo ?? "").isEmpty }

    /// 고른 울림. 고른 적이 없으면 nil(빈 별).
    var rating: Int? { draftRating ?? saved?.rating }

    var text: String { draftMemo ?? saved?.memo ?? "" }

    /// `"<글자 수> / <상한>"`. 상한을 받지 못했으면 nil.
    var memoCounterText: String? {
        memoMaxLength.map { "\(FeelingEditor.length(text)) / \($0)" }
    }

    /// 저장한 것과 다르게 골랐거나 썼는지.
    var hasChanges: Bool {
        rating != saved?.rating || FeelingEditor.sentMemo(text) != (saved?.memo ?? "")
    }

    var canSave: Bool { phase == .loaded && hasChanges && !isSaving }

    /// 울림을 고른다. 보내지는 않는다. 고른 단계를 다시 눌러도 비우지 않는다.
    func selectRating(_ rating: Int) {
        saveError = nil
        draftRating = rating
    }

    /// 한 줄 감상 입력. 상한을 넘는 글자는 자른다.
    func setText(_ text: String) {
        saveError = nil
        draftMemo = FeelingEditor.clamped(text, to: memoMaxLength)
    }

    /// 상세를 아직 받지 않았으면 받는다.
    func onAppear() async {
        guard phase != .loaded else { return }
        phase = .loading
        do {
            _ = try await store.loadHighlight(id: id)
            phase = .loaded
        } catch {
            phase = .failed
        }
    }

    /// 울림과 한 줄 감상을 저장한다. 감정은 저장한 값 그대로. 저장했으면 true(시트를 닫는다).
    func save() async -> Bool {
        guard canSave else { return !hasChanges }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        do {
            _ = try await store.saveHighlightFeeling(
                id: id, rating: rating, emotions: saved?.emotions ?? [], memo: FeelingEditor.sentMemo(text))
        } catch {
            saveError = ErrorText.message(for: error, failed: .save)
            return false
        }
        draftRating = nil
        draftMemo = nil
        return true
    }
}
