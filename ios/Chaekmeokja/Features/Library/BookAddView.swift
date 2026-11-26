import DesignSystem
import SwiftUI

/// 책 추가 시트(S04). 모양은 `v2-BookAdd`, `v2-BookAddDuplicate` 보드.
struct BookAddView: View {
    @Bindable var model: BookAddModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDiscard = false
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: .libraryAddTitlePlaceholder), text: $model.title)
                        // 책 제목은 사전에 없는 낱말이 많다. "Yesy"를 "Yes"로 고치지 않는다(QA13-12).
                        .autocorrectionDisabled()
                        .focused($isTitleFocused)
                    if let message = model.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                    }
                    // 시안에 없는 링크. 그 책의 ID를 알 때만 보인다.
                    if model.showsOpenDuplicate {
                        Button(String(localized: .libraryAddOpenBook)) { model.openDuplicate() }
                            .font(.footnote.weight(.semibold))
                    }
                    if model.showsStartDuplicate {
                        Button(String(localized: .libraryStartDuplicate)) { Task { await model.startDuplicate() } }
                            .font(.footnote.weight(.semibold))
                    }
                } header: {
                    Text(.libraryAddTitleHeader)
                }
                Section(String(localized: .libraryAddAuthorHeader)) {
                    TextField(String(localized: .libraryAddAuthorPlaceholder), text: $model.author)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(String(localized: .libraryBookAddTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) {
                        if model.isDirty { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .accessibilityLabel(String(localized: .libraryBookAddClose))
                    .confirmationDialog(
                        String(localized: .libraryBookAddDiscardTitle), isPresented: $isConfirmingDiscard
                    ) {
                        Button(String(localized: .libraryAddDiscard), role: .destructive) { dismiss() }
                        Button(String(localized: .libraryAddKeepWriting), role: .cancel) {}
                    }
                }
            }
            // 아래에 하나뿐인 주요 버튼은 가로를 채우고(QA6-05), 바 배경 없이 가장자리 효과로 흐린다(QA8-02).
            .safeAreaBar(edge: .bottom) {
                // 추가하면 바로 독서를 시작한다. 버튼이 그 일을 말한다(QA13-12).
                Button(String(localized: .libraryBookAddAddAndStart)) { Task { await model.add() } }
                    .dsPrimary(fullWidth: true)
                    .disabled(!model.canAdd)
                    .padding(DSSpacing.s4)
            }
        }
        .interactiveDismissDisabled(model.isDirty)
        // 열면 제목 칸에 커서.
        .onAppear { isTitleFocused = true }
    }
}
