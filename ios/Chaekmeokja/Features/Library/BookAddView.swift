import DesignSystem
import SwiftUI

/// 책 추가 시트(S04). 모양은 `v2-BookAdd`, `v2-BookAddDuplicate` 보드.
struct BookAddView: View {
    @Bindable var model: BookAddModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("책 제목", text: $model.title)
                    if let message = model.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                    }
                    // 시안에 없는 링크(spec Decisions). 그 책의 ID를 알 때만 보인다.
                    if model.showsOpenDuplicate {
                        Button("책 보기") { model.openDuplicate() }
                            .font(.footnote.weight(.semibold))
                    }
                    if model.showsStartDuplicate {
                        Button("그 책으로 독서 시작") { Task { await model.startDuplicate() } }
                            .font(.footnote.weight(.semibold))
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
                    Button(role: .close) {
                        if model.isDirty { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .accessibilityLabel("닫기")
                    .confirmationDialog("적은 내용을 버릴까요?", isPresented: $isConfirmingDiscard) {
                        Button("적은 내용 버리기", role: .destructive) { dismiss() }
                        Button("계속 쓰기", role: .cancel) {}
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                Button("추가") { Task { await model.add() } }
                    .dsPrimary()
                    .disabled(!model.canAdd)
                    .padding(DSSpacing.s4)
            }
        }
        .interactiveDismissDisabled(model.isDirty)
    }
}
