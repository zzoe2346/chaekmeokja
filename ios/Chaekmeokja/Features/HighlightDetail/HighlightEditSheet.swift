import DesignSystem
import SwiftUI

/// 직접 고치기 시트. 모양은 `v2-HighlightEdit` 보드.
struct HighlightEditSheet: View {
    @Bindable var model: HighlightDetailModel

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
            .navigationTitle("직접 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { model.isEditSheetPresented = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                }
            }
        }
    }
}
