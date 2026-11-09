import DesignSystem
import SwiftUI

/// 제안 문구 고치기(ACT-03). 저장 전이라 기기에만 둔다.
struct ActionEditSheet: View {
    let model: ActionSuggestModel

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                TextField(
                    "해볼 것",
                    text: Binding(get: { model.editText }, set: { model.setEditText($0) }),
                    axis: .vertical
                )
                .lineLimit(3...8)
                .padding(DSSpacing.s3)
                .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.md))
                Text(model.editCounterText)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Spacer()
            }
            .padding(DSSpacing.s4)
            .background(DSColor.bg)
            .navigationTitle("문구 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("취소") { model.cancelEdit() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { model.finishEdit() }
                        .disabled(!model.isEditDoneEnabled)
                }
            }
        }
        .presentationDetents([.medium])
    }
}
