import SwiftUI

/// 책 고치기 시트(S15 더 보기 → "제목과 저자 고치기"). 칸과 길이 규칙은 책 추가 시트(S04)와 같다.
struct BookEditSheet: View {
    @Bindable var model: BookDetailModel
    /// 시트를 열 때의 제목과 저자. 고쳤는지 이것과 견준다.
    @State private var initialTitle: String
    @State private var initialAuthor: String
    @State private var isConfirmingDiscard = false

    init(model: BookDetailModel) {
        self.model = model
        _initialTitle = State(initialValue: model.editTitle)
        _initialAuthor = State(initialValue: model.editAuthor)
    }

    private var isDirty: Bool { model.editTitle != initialTitle || model.editAuthor != initialAuthor }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: .bookDetailEditTitlePlaceholder), text: $model.editTitle)
                } header: {
                    Text(.bookDetailEditTitleHeader)
                } footer: {
                    EditFieldFooter(
                        error: model.editTitleError,
                        counter: model.editTitleCounterText,
                        isOverLimit: model.isEditTitleOverLimit
                    )
                }
                Section {
                    TextField(String(localized: .bookDetailEditAuthorPlaceholder), text: $model.editAuthor)
                } header: {
                    Text(.bookDetailEditAuthorHeader)
                } footer: {
                    EditFieldFooter(
                        error: model.editError,
                        counter: model.editAuthorCounterText,
                        isOverLimit: model.isEditAuthorOverLimit
                    )
                }
            }
            .navigationTitle(String(localized: .bookDetailMenuEdit))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { model.cancelEditing() }
                    }
                    .disabled(model.isSaving)
                    .confirmationDialog("고친 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("고친 내용 버리기", role: .destructive) { model.cancelEditing() }
                        Button(String(localized: .bookDetailEditKeepEditing), role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: .bookDetailEditSave), role: .confirm) { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                }
            }
        }
        .interactiveDismissDisabled(isDirty || model.isSaving)
    }
}
