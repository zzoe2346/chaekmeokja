import DesignSystem
import SwiftUI

/// 문장 탭 쇼츠의 감상 버튼이 여는 시트. 문장을 위에 두고 한 줄 감상을 쓰거나 고친다.
/// 울림은 여기서 고르지 않는다(문장 상세의 "내 감상" 칸).
struct SentenceNoteSheet: View {
    @State var model: SentenceNoteModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool
    @State private var isConfirmingDiscard = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(
                    String(localized: model.hasSavedNote ? .mySentencesNoteEdit : .mySentencesNoteWrite)
                )
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: .highlightEditCancel)) {
                            if model.hasChanges { isConfirmingDiscard = true } else { dismiss() }
                        }
                        .disabled(model.isSaving)
                        .confirmationDialog(
                            String(localized: .highlightDiscardTitle), isPresented: $isConfirmingDiscard
                        ) {
                            Button(String(localized: .highlightDiscardConfirm), role: .destructive) { dismiss() }
                            Button(String(localized: .highlightEditKeepEditing), role: .cancel) {}
                        }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: .highlightSave), role: .confirm) {
                            Task { if await model.save() { dismiss() } }
                        }
                        .disabled(!model.canSave)
                    }
                }
        }
        .interactiveDismissDisabled(model.hasChanges || model.isSaving)
        .presentationDetents([.medium, .large])
        .task { await model.onAppear() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loaded:
            form
        case .loading:
            DSLoadingRow(String(localized: .mySentencesNoteLoading))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
        case .failed, .notFound:
            LoadFailedState(title: String(localized: .mySentencesNoteLoadFailed)) {
                Task { await model.onAppear() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
        }
    }

    private var form: some View {
        Form {
            Section {
                Text(model.sentence)
                    .sentenceStyle(.sentenceMuted)
                    .foregroundStyle(DSColor.inkSecondary)
                    .lineLimit(4)
                TextField(
                    String(localized: .feelingMemoPlaceholder),
                    text: Binding(get: { model.text }, set: { model.setText($0) }),
                    axis: .vertical
                )
                .lineLimit(3...8)
                .dsTextStyle(.body)
                .focused($isFocused)
            } footer: {
                EditFieldFooter(
                    error: model.saveError, counter: model.editor.memoCounterText, isOverLimit: false)
            }
        }
        .dsListBackground()
        .dsAnimation(value: model.saveError)
        .onAppear { isFocused = true }
    }
}
