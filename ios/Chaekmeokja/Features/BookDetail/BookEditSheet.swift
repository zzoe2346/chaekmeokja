import DesignSystem
import SwiftUI

/// 책 고치기 시트(S15 더 보기 → "제목과 저자 고치기"). 칸과 길이 규칙은 책 추가 시트(S04)와 같다.
struct BookEditSheet: View {
    @Bindable var model: BookDetailModel

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("[책 제목]", text: $model.editTitle)
                    if let message = model.editTitleError {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                    }
                } header: {
                    Text("제목")
                }
                Section {
                    TextField("저자", text: $model.editAuthor)
                } header: {
                    Text("저자 (선택)")
                } footer: {
                    if let error = model.editError {
                        Text(error)
                            .foregroundStyle(DSColor.warning)
                    }
                }
            }
            .navigationTitle("제목과 저자 고치기")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기", systemImage: "xmark") { model.cancelEditing() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("저장") { Task { await model.saveEdit() } }
                    .dsPrimary()
                    .disabled(!model.canSaveEdit)
                    .padding(DSSpacing.s4)
            }
        }
    }
}
