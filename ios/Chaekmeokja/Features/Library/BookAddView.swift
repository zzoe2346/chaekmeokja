import APIClient
import DesignSystem
import SwiftUI

/// 책 추가(S04). 모양은 `v2-BookAdd`, `v2-BookAddDuplicate` 보드.
///
/// 빈 서재의 "독서 시작"은 시트로 띄우고(`isPushed` false, 제 스택과 닫기 버튼),
/// 책 고르기 시트의 "새 책 추가"는 그 시트 안 스택에 쌓는다(`isPushed` true, 뒤로 가기와 가장자리 손짓으로 돌아간다).
struct BookAddView: View {
    @Bindable var model: BookAddModel
    var isPushed = false
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDiscard = false
    @FocusState private var isTitleFocused: Bool
    @Environment(AppModel.self) private var appModel
    /// 제목 칸 줄(입력 칸과 책 찾기 버튼)의 전역 자리. 처음 한 번 비추는 안내가 쓴다.
    @State private var titleRowFrame: CGRect?
    @State private var searchTipClosed = false

    var body: some View {
        Group {
            if isPushed {
                form
            } else {
                NavigationStack { form }
            }
        }
        .overlay { searchTip }
    }

    // MARK: 책 찾기 안내

    /// 책 찾기가 있으면 처음 한 번 제목 칸을 비춘다. 비춘 칸은 그대로 눌러 쓸 수 있다.
    private var showsSearchTip: Bool {
        !searchTipClosed && model.bookSearch != nil && model.picked == nil && titleRowFrame != nil
            && !appModel.onboardingStore.hasSeen(.bookSearch)
    }

    @ViewBuilder
    private var searchTip: some View {
        if showsSearchTip, let row = titleRowFrame {
            DSCoachMark(hole: row.insetBy(dx: -6, dy: -6), cornerRadius: row.height / 2 + 6) {
                DSCoachTip(
                    title: String(localized: .tipBookSearchTitle), message: String(localized: .tipBookSearchBody)
                ) {
                    Button(String(localized: .coachGotIt)) { closeSearchTip() }
                        .dsPrimary()
                }
            }
            .ignoresSafeArea()
            .transition(DSTransition.fade)
        }
    }

    private func closeSearchTip() {
        guard !searchTipClosed else { return }
        appModel.onboardingStore.markSeen(.bookSearch)
        DSMotion.perform { searchTipClosed = true }
    }

    private var showsSearchHint: Bool {
        guard model.picked == nil, let search = model.bookSearch else { return false }
        return search.results.isEmpty && !search.isEmpty
    }

    private var form: some View {
        Form {
            Section {
                HStack(spacing: DSSpacing.s3) {
                    TextField(String(localized: .libraryAddTitlePlaceholder), text: $model.title)
                        // 책 제목은 사전에 없는 낱말이 많다. "Yesy"를 "Yes"로 고치지 않는다.
                        .autocorrectionDisabled()
                        .focused($isTitleFocused)
                        // 키보드 "검색"도 검색 버튼과 같다. 글자를 칠 때마다 찾지 않는다.
                        .submitLabel(model.isSearchEnabled ? .search : .done)
                        .onSubmit { Task { await model.search() } }
                    // 검색에서 고른 책은 제목 옆에 작은 표지를 보인다.
                    if let picked = model.picked {
                        BookCover(
                            .s, title: picked.title, paletteIndex: BookCoverPalette.index(for: picked.id),
                            imageURL: picked.coverUrl)
                    } else if let search = model.bookSearch {
                        BookSearchButton(search: search, query: model.title) {
                            closeSearchTip()
                            Task { await model.search() }
                        }
                    }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: { frame in
                    titleRowFrame = frame
                }
            } header: {
                Text(.libraryAddTitleHeader)
            } footer: {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    // 검색으로 고르면 표지가 함께 들어온다. 고르기 전, 결과가 없을 때만 알려 준다.
                    if showsSearchHint {
                        Text(.libraryAddSearchHint)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                    // 제목 아래 글자 수. 상한은 app-config `bookTitleMaxLength`.
                    EditFieldFooter(error: nil, counter: model.titleCounterText, isOverLimit: model.isTitleOverLimit)
                }
            }
            if let search = model.bookSearch {
                // 책 검색 결과. 고르면 제목과 저자를 채우고 표지를 함께 넣는다.
                BookSearchResults(search: search) { model.pick($0) }
            }
            if let duplicate = model.duplicateBook {
                // 같은 책: 그 책 줄(누르면 책 보기)과 꽉 찬 캡슐. 아래 주 버튼은 꺼진다.
                Section {
                    Button {
                        model.openDuplicate()
                    } label: {
                        DSNavRow {
                            HStack(spacing: DSSpacing.s3) {
                                duplicateCover(duplicate)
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
        // 검색 결과, 같은 책 줄, 오류, 고른 표지가 튀지 않고 흐려지며 바뀐다.
        .dsAnimation(value: model.bookSearch?.results.map(\.id))
        .dsAnimation(value: model.bookSearch?.isEmpty)
        .dsAnimation(value: model.picked?.id)
        .dsAnimation(value: showsSearchHint)
        .dsAnimation(value: model.duplicateBookId)
        .dsAnimation(value: model.message)
        .navigationTitle(String(localized: .libraryBookAddTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // 쌓인 화면은 시스템 뒤로 가기로 돌아간다. 닫기 버튼은 시트 첫 화면에만 둔다.
            if !isPushed {
                ToolbarItem(placement: .cancellationAction) {
                    // 입력 시트 위 막대는 "취소". 적은 것이 있으면 버릴지 묻는다.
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
        // 아래에 하나뿐인 주요 버튼은 가로를 채우고, 바 배경 없이 가장자리 효과로 흐린다.
        .dsBottomBar {
            // 시작 모드는 추가하면 바로 독서를 시작한다. 버튼이 그 일을 말한다.
            // 서재 "읽고 있는 책" +로 연 더하기만 모드는 "책 추가".
            // 책을 넣고 독서를 시작하는 동안 글자 옆에 작은 돌림표.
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
    }
}

extension BookAddView {
    /// 같은 책 줄의 작은 표지. 표지 그림 주소가 있으면 덮는다.
    fileprivate func duplicateCover(_ book: BookAddModel.DuplicateBook) -> some View {
        BookCover(.s, title: book.title, paletteIndex: book.paletteIndex, imageURL: book.coverURL)
    }
}
