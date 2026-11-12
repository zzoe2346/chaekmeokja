import SwiftUI

/// 해보기 고치기 시트(S18 더 보기 → "해보기 고치기"). 틀은 문장·책 고치기 시트와 같다.
struct ActionDetailEditSheet: View {
    @Bindable var model: ActionDetailModel
    /// 시트를 열 때의 글. 고쳤는지 이것과 견준다.
    @State private var initialText: String
    @State private var isConfirmingDiscard = false

    init(model: ActionDetailModel) {
        self.model = model
        _initialText = State(initialValue: model.editText)
    }

    private var isDirty: Bool { model.editText != initialText }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("해볼 것", text: $model.editText, axis: .vertical)
                        .lineLimit(3...8)
                } footer: {
                    EditFieldFooter(
                        error: model.editError,
                        counter: model.editCounterText,
                        isOverLimit: model.isEditOverLimit
                    )
                }
            }
            .navigationTitle("해보기 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { model.cancelEditing() }
                    }
                    .disabled(model.isSaving)
                    .confirmationDialog("고친 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("고친 내용 버리기", role: .destructive) { model.cancelEditing() }
                        Button("계속 고치기", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", role: .confirm) { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                }
            }
        }
        .interactiveDismissDisabled(isDirty || model.isSaving)
    }
}
