import DesignSystem
import SwiftUI

/// 문장 고치기 시트(S13 더 보기 → "문장 고치기"). 모양은 `v2-HighlightEdit` 보드.
/// 사진 있는 문장은 쪽수 줄도 여기서 고친다(SEO-233, 캔버스 ScreensSentences "문장 고치기 · 쪽수 고치기").
struct HighlightEditSheet: View {
    @Bindable var model: HighlightDetailModel
    @State private var isConfirmingDiscard = false

    /// 저장하지 않은 글이나 쪽수가 있는지. 글만 저장되고 쪽수가 실패했으면 쪽수만 남는다.
    private var isDirty: Bool { model.hasUnsavedEdit }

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
                if model.showsPageField {
                    pageSection
                }
            }
            .dsListBackground()
            // 저장 실패 줄이 튀지 않게.
            .dsAnimation(value: model.pageError)
            .dsAnimation(value: model.editError)
            .navigationTitle(String(localized: .highlightEditText))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: .highlightEditCancel)) {
                        if isDirty { isConfirmingDiscard = true } else { model.isEditSheetPresented = false }
                    }
                    .disabled(model.isSavingEdit)
                    .confirmationDialog(String(localized: .highlightDiscardTitle), isPresented: $isConfirmingDiscard) {
                        Button(String(localized: .highlightDiscardConfirm), role: .destructive) {
                            model.isEditSheetPresented = false
                        }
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

    /// 쪽수 줄. 숫자 키패드, 1~9999, 비우면 쪽수 없음. 되짚어 보기 원본 보기의 쪽수 줄과 같은 규칙.
    private var pageSection: some View {
        Section {
            LabeledContent(String(localized: .highlightPagePlaceholder)) {
                TextField(String(localized: .highlightPagePlaceholder), text: $model.pageText)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
            }
        } header: {
            Text(.highlightPagePlaceholder)
        } footer: {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                // 쪽수만 저장하지 못했으면(409 등) 줄 바로 아래.
                if let error = model.pageError {
                    DSInlineError(error)
                }
                Text(model.pageHints.joined(separator: ". "))
                    .dsTextStyle(.note)
            }
        }
    }
}
