import DesignSystem
import SwiftUI

/// 제안 문구 고치기(ACT-03). 저장 전이라 기기에만 둔다.
struct ActionEditSheet: View {
    let model: ActionSuggestModel
    /// 시트를 열 때의 문구. 고쳤는지 이것과 견준다.
    @State private var initialText: String
    @State private var isConfirmingDiscard = false

    init(model: ActionSuggestModel) {
        self.model = model
        _initialText = State(initialValue: model.editText)
    }

    private var isDirty: Bool { model.editText != initialText }

    var body: some View {
        NavigationStack {
            // 칸과 칸 아래 줄은 문장·책·해보기 고치기 시트와 같은 틀.
            Form {
                Section {
                    TextField(
                        String(localized: .actionSuggestEditField),
                        text: Binding(get: { model.editText }, set: { model.setEditText($0) }),
                        axis: .vertical
                    )
                    .lineLimit(3...8)
                } footer: {
                    EditFieldFooter(error: nil, counter: model.editCounterText, isOverLimit: false)
                }
            }
            .dsListBackground()
            .navigationTitle(String(localized: .actionSuggestEditTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: .actionSuggestEditCancel)) {
                        if isDirty { isConfirmingDiscard = true } else { model.cancelEdit() }
                    }
                    .confirmationDialog(
                        String(localized: .actionSuggestDiscardTitle), isPresented: $isConfirmingDiscard
                    ) {
                        Button(String(localized: .actionSuggestDiscardConfirm), role: .destructive) {
                            model.cancelEdit()
                        }
                        Button(String(localized: .actionSuggestEditKeepEditing), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: .actionSuggestSave), role: .confirm) { model.finishEdit() }
                        .disabled(!model.isEditDoneEnabled)
                }
            }
        }
        .interactiveDismissDisabled(isDirty)
    }
}
