import DesignSystem
import SwiftUI

/// 책 추가(S04). 모양은 `v2-BookAdd`, `v2-BookAddDuplicate` 보드.
///
/// 빈 서재의 "독서 시작"은 시트로 띄우고(`isPushed` false, 제 스택과 닫기 버튼),
/// 책 고르기 시트의 "새 책 추가"는 그 시트 안 스택에 쌓는다(`isPushed` true, 뒤로 가기와 가장자리 손짓으로 돌아간다, SEO-209).
struct BookAddView: View {
    @Bindable var model: BookAddModel
    var isPushed = false
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDiscard = false
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        if isPushed {
            form
        } else {
            NavigationStack { form }
        }
    }

    private var form: some View {
        Form {
            Section {
                TextField(String(localized: .libraryAddTitlePlaceholder), text: $model.title)
                    // 책 제목은 사전에 없는 낱말이 많다. "Yesy"를 "Yes"로 고치지 않는다(QA13-12).
                    .autocorrectionDisabled()
                    .focused($isTitleFocused)
                if let message = model.message {
                    DSInlineError(message)
                }
                // 시안에 없는 링크. 그 책의 ID를 알 때만 보인다.
                if model.showsOpenDuplicate {
                    Button(String(localized: .libraryAddOpenBook)) { model.openDuplicate() }
                        .dsTextStyle(.sectionTitle)
                }
                if model.showsStartDuplicate {
                    Button(String(localized: .libraryStartDuplicate)) { Task { await model.startDuplicate() } }
                        .dsTextStyle(.sectionTitle)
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
            // 쌓인 화면은 시스템 뒤로 가기로 돌아간다. 닫기 버튼은 시트 첫 화면에만 둔다.
            if !isPushed {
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
        }
        // 아래에 하나뿐인 주요 버튼은 가로를 채우고(QA6-05), 바 배경 없이 가장자리 효과로 흐린다(QA8-02).
        .dsBottomBar {
            // 추가하면 바로 독서를 시작한다. 버튼이 그 일을 말한다(QA13-12).
            Button(String(localized: .libraryBookAddAddAndStart)) { Task { await model.add() } }
                .dsPrimary(fullWidth: true)
                .disabled(!model.canAdd)
        }
        .interactiveDismissDisabled(model.isDirty)
        // 열면 제목 칸에 커서.
        .onAppear { isTitleFocused = true }
    }
}
