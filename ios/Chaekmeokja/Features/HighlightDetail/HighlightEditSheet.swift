import SwiftUI

/// 문장 고치기 시트(S13 더 보기 → "문장 고치기"). 모양은 `v2-HighlightEdit` 보드.
struct HighlightEditSheet: View {
    @Bindable var model: HighlightDetailModel
    /// 시트를 열 때의 글. 고쳤는지 이것과 견준다.
    @State private var initialText: String
    @State private var isConfirmingDiscard = false

    init(model: HighlightDetailModel) {
        self.model = model
        _initialText = State(initialValue: model.editText)
    }

    private var isDirty: Bool { model.editText != initialText }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: .highlightEditPlaceholder), text: $model.editText, axis: .vertical)
                        .lineLimit(4...12)
                } footer: {
                    EditFieldFooter(
                        error: model.editError,
                        counter: model.editCounterText,
                        isOverLimit: model.isEditOverLimit
                    )
                }
            }
            .navigationTitle("문장 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { model.isEditSheetPresented = false }
                    }
                    .disabled(model.isSavingEdit)
                    .confirmationDialog("고친 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("고친 내용 버리기", role: .destructive) { model.isEditSheetPresented = false }
                        Button(String(localized: .highlightEditKeepEditing), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: .highlightSave), role: .confirm) { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                }
            }
        }
        .interactiveDismissDisabled(isDirty || model.isSavingEdit)
    }
}
