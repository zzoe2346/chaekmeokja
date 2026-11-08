import DesignSystem
import SwiftUI

/// 책 추가 시트(S04). 모양은 `v2-BookAdd`, `v2-BookAddDuplicate` 보드.
struct BookAddView: View {
    @Bindable var model: BookAddModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("[책 제목]", text: $model.title)
                    if let message = model.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                    }
                } header: {
                    Text("제목")
                }
                Section("저자 (선택)") {
                    TextField("저자", text: $model.author)
                }
            }
            .navigationTitle("책 추가")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("추가") { Task { await model.add() } }
                    .dsPrimary()
                    .disabled(!model.canAdd)
                    .padding(DSSpacing.s4)
            }
        }
    }
}
