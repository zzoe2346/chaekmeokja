import APIClient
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
                HStack(spacing: DSSpacing.s3) {
                    TextField(String(localized: .libraryAddTitlePlaceholder), text: $model.title)
                        // 책 제목은 사전에 없는 낱말이 많다. "Yesy"를 "Yes"로 고치지 않는다(QA13-12).
                        .autocorrectionDisabled()
                        .focused($isTitleFocused)
                    // 검색에서 고른 책은 제목 옆에 작은 표지를 보인다.
                    if let picked = model.picked {
                        BookCover(
                            .s, title: picked.title, paletteIndex: BookCoverPalette.index(for: picked.id),
                            imageURL: picked.coverUrl)
                    }
                }
            } header: {
                Text(.libraryAddTitleHeader)
            } footer: {
                // 제목 아래 글자 수. 상한은 app-config `bookTitleMaxLength`(SEO-231).
                EditFieldFooter(error: nil, counter: model.titleCounterText, isOverLimit: model.isTitleOverLimit)
            }
            if !model.searchResults.isEmpty {
                // 책 검색 결과. 고르면 제목과 저자를 채우고 표지를 함께 넣는다.
                Section(String(localized: .libraryAddSearchHeader)) {
                    ForEach(model.searchResults) { book in
                        Button {
                            model.pick(book)
                        } label: {
                            FoundBookRow(book: book)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let duplicate = model.duplicateBook {
                // 같은 책: 그 책 줄(누르면 책 보기)과 꽉 찬 캡슐. 아래 주 버튼은 꺼진다(SEO-231).
                Section {
                    Button {
                        model.openDuplicate()
                    } label: {
                        DSNavRow {
                            HStack(spacing: DSSpacing.s3) {
                                BookCover(.s, title: duplicate.title, paletteIndex: duplicate.paletteIndex)
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(duplicate.title)
                                        .dsTextStyle(.itemTitle)
                                        .foregroundStyle(DSColor.ink)
                                    if let message = model.message {
                                        Text(message)
                                            .dsTextStyle(.note)
                                            .foregroundStyle(DSColor.warning)
                                    }
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(String(localized: .libraryAddOpenBook))
                    // 책 줄과 캡슐을 한 묶음으로 보이게 사이 선을 숨긴다.
                    .listRowSeparator(.hidden, edges: .bottom)
                    Button(String(localized: .libraryStartDuplicate), systemImage: "book.fill") {
                        Task { await model.startDuplicate() }
                    }
                    .dsCapsule(.filled)
                    .frame(maxWidth: .infinity)
                }
            } else if let message = model.message {
                Section {
                    DSInlineError(message)
                }
            }
            Section(String(localized: .libraryAddAuthorHeader)) {
                TextField(String(localized: .libraryAddAuthorPlaceholder), text: $model.author)
                    .autocorrectionDisabled()
            }
        }
        .dsListBackground()
        .navigationTitle(String(localized: .libraryBookAddTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 쌓인 화면은 시스템 뒤로 가기로 돌아간다. 닫기 버튼은 시트 첫 화면에만 둔다.
            if !isPushed {
                ToolbarItem(placement: .cancellationAction) {
                    // 입력 시트 위 막대는 "취소"(SEO-231). 적은 것이 있으면 버릴지 묻는다.
                    Button(String(localized: .libraryBookAddCancel)) {
                        if model.isDirty { isConfirmingDiscard = true } else { dismiss() }
                    }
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
            // 시작 모드는 추가하면 바로 독서를 시작한다. 버튼이 그 일을 말한다(QA13-12).
            // 서재 "읽고 있는 책" +로 연 더하기만 모드는 "책 추가"(SEO-256).
            // 책을 넣고 독서를 시작하는 동안 글자 옆에 작은 돌림표(SEO-231).
            Button {
                Task { await model.add() }
            } label: {
                DSBusyLabel(
                    model.mode == .add
                        ? String(localized: .libraryBookAddTitle) : String(localized: .libraryBookAddAddAndStart),
                    isBusy: model.isBusy)
            }
            .dsPrimary(fullWidth: true)
            .disabled(!model.canAdd)
        }
        .interactiveDismissDisabled(model.isDirty)
        // 열면 제목 칸에 커서.
        .onAppear { isTitleFocused = true }
        // 글자를 멈추고 잠시 뒤 찾는다. 더 치면 앞 검색은 취소된다.
        .task(id: model.title) {
            guard model.isSearchEnabled else { return }
            try? await Task.sleep(for: Self.searchDelay)
            guard !Task.isCancelled else { return }
            await model.search()
        }
    }

    /// 검색 전 기다림. 한 글자마다 서버를 부르지 않는다.
    private static let searchDelay: Duration = .milliseconds(350)
}

/// 책 검색 결과 한 줄: 작은 표지, 제목, 저자와 출판사.
private struct FoundBookRow: View {
    let book: FoundBook

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            BookCover(
                .s, title: book.title, paletteIndex: BookCoverPalette.index(for: book.id), imageURL: book.coverUrl)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(book.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                    .lineLimit(2)
                if !byline.isEmpty {
                    Text(byline)
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.inkSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var byline: String {
        ([book.authors.joined(separator: ", ")] + [book.publisher ?? ""]).filter { !$0.isEmpty }.joined(
            separator: "  ")
    }
}
