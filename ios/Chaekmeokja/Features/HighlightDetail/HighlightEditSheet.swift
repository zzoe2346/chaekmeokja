import DesignSystem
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
                    TextField("문장", text: $model.editText, axis: .vertical)
                        .lineLimit(4...12)
                } footer: {
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        if let error = model.editError {
                            Text(error).foregroundStyle(.red)
                        }
                        Text("처음 읽은 글자는 따로 남아요")
                    }
                }
            }
            .navigationTitle("문장 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { model.isEditSheetPresented = false }
                    }
                    .confirmationDialog("고친 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("변경 사항 버리기", role: .destructive) { model.isEditSheetPresented = false }
                        Button("계속 고치기", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장", role: .confirm) { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                }
            }
        }
        .interactiveDismissDisabled(isDirty)
    }
}
