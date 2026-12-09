import APIClient
import DesignSystem
import SwiftUI

/// 책 고치기 시트(S15 더 보기 → "제목과 저자 고치기"). 칸과 길이 규칙은 책 추가 시트(S04)와 같다.
struct BookEditSheet: View {
    @Bindable var model: BookDetailModel
    /// 시트를 열 때의 제목과 저자. 고쳤는지 이것과 견준다.
    @State private var initialTitle: String
    @State private var initialAuthor: String
    @State private var initialPublisher: String
    @State private var isConfirmingDiscard = false

    init(model: BookDetailModel) {
        self.model = model
        _initialTitle = State(initialValue: model.editTitle)
        _initialAuthor = State(initialValue: model.editAuthor)
        _initialPublisher = State(initialValue: model.editPublisher)
    }

    private var isDirty: Bool {
        model.editPicked != nil || model.editTitle != initialTitle || model.editAuthor != initialAuthor
            || model.editPublisher != initialPublisher
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: DSSpacing.s3) {
                        TextField(String(localized: .bookDetailEditTitlePlaceholder), text: $model.editTitle)
                            .autocorrectionDisabled()
                            .submitLabel(model.editSearch == nil ? .done : .search)
                            .onSubmit { Task { await model.searchForEdit() } }
                        if let search = model.editSearch {
                            BookSearchButton(search: search, query: model.editTitle) {
                                Task { await model.searchForEdit() }
                            }
                        }
                        // 지금 표지, 또는 찾아서 고른 책의 표지.
                        if model.editSearch != nil {
                            BookCover(
                                .s, title: model.editTitle, paletteIndex: BookCoverPalette.index(for: model.id),
                                imageURL: model.editCoverURL)
                        }
                    }
                } header: {
                    Text(.bookDetailEditTitleHeader)
                } footer: {
                    EditFieldFooter(
                        error: model.editTitleError,
                        counter: model.editTitleCounterText,
                        isOverLimit: model.isEditTitleOverLimit
                    )
                }
                if let search = model.editSearch {
                    // 찾은 책. 고르면 제목·저자를 채우고 저장할 때 표지도 바꾼다.
                    BookSearchResults(search: search) { model.pickForEdit($0) }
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
                Section {
                    TextField(String(localized: .bookDetailEditPublisherPlaceholder), text: $model.editPublisher)
                        .autocorrectionDisabled()
                } header: {
                    Text(.bookDetailEditPublisherHeader)
                }
            }
            .dsListBackground()
            // 저장 실패 줄이 튀지 않게.
            .dsAnimation(value: model.editTitleError)
            .dsAnimation(value: model.editError)
            .navigationTitle(String(localized: .bookDetailMenuEdit))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: .bookDetailEditCancel)) {
                        if isDirty { isConfirmingDiscard = true } else { model.cancelEditing() }
                    }
                    .disabled(model.isSaving)
                    .confirmationDialog(String(localized: .bookDetailDiscardTitle), isPresented: $isConfirmingDiscard) {
                        Button(String(localized: .bookDetailDiscardConfirm), role: .destructive) {
                            model.cancelEditing()
                        }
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
