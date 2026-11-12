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
                    Button("취소") {
                        if isDirty { isConfirmingDiscard = true } else { model.cancelEdit() }
                    }
                    .confirmationDialog("고친 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("고친 내용 버리기", role: .destructive) { model.cancelEdit() }
                        Button("계속 고치기", role: .cancel) {}
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료", role: .confirm) { model.finishEdit() }
                        .disabled(!model.isEditDoneEnabled)
                }
            }
        }
        .presentationDetents([.medium])
        .interactiveDismissDisabled(isDirty)
    }
}
