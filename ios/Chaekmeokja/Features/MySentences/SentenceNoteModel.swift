import APIClient
import Foundation
import Observation

/// 문장 탭 쇼츠의 감상 버튼이 여는 한 줄 감상 시트의 화면 상태.
///
/// 저장은 문장 상세와 같은 `FeelingEditor`가 한다. 편집기는 울림·감정·한 줄 감상을 함께 보내므로,
/// 문장 상세를 받기 전에는 글을 쓰게 하지 않는다(받지 않은 울림을 "스쳐 감"으로 덮지 않게).
@MainActor
@Observable
final class SentenceNoteModel {
    let id: String
    let editor: FeelingEditor
    private(set) var phase: LoadPhase
    private(set) var isSaving = false
    /// 저장 실패 문구. 입력 칸 아래 한 줄.
    private(set) var saveError: String?

    private let store: DataStore

    init(id: String, store: DataStore, memoMaxLength: Int?) {
        self.id = id
        self.store = store
        self.editor = FeelingEditor(highlightId: id, store: store, memoMaxLength: memoMaxLength)
        self.phase = store.highlightDetail(id: id) == nil ? .loading : .loaded
    }

    /// 시트 머리에 보이는 문장.
    var sentence: String { store.highlight(id: id)?.text ?? "" }

    /// 저장한 한 줄 감상이 있으면 "감상 고치기", 없으면 "감상 쓰기".
    var hasSavedNote: Bool { !(store.highlightDetail(id: id)?.feeling?.memo ?? "").isEmpty }

    var text: String { editor.value.memo }

    /// 저장한 것과 다르게 썼는지.
    var hasChanges: Bool {
        FeelingEditor.sentMemo(editor.value.memo) != (store.highlightDetail(id: id)?.feeling?.memo ?? "")
    }

    var canSave: Bool { phase == .loaded && hasChanges && !isSaving }

    func setText(_ text: String) {
        saveError = nil
        editor.setMemo(text)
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

    /// 한 줄 감상을 저장한다. 저장했으면 true(시트를 닫는다).
    func save() async -> Bool {
        guard canSave else { return !hasChanges }
        isSaving = true
        saveError = nil
        defer { isSaving = false }
        await editor.saveMemo()
        if editor.isErrorPresented {
            saveError = editor.error
            editor.isErrorPresented = false
            return false
        }
        return true
    }
}
