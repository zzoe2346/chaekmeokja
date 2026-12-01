import APIClient
import DesignSystem
import SwiftUI

/// 해보기(S14). 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해보기 탭의 뿌리(`isRoot`)는 제 `NavigationStack`을 갖는다.
/// 책 상세의 "해보기 N개 모두 보기"는 `bookId`로 거른 모델과 책 제목으로 부른 쪽 스택에 쌓는다.
struct ActionListView: View {
    @State private var model: ActionListModel
    let title: String
    let isRoot: Bool
    @Environment(\.openHighlight) private var openInParent
    @Environment(AppModel.self) private var appModel
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    init(model: ActionListModel, title: String = String(localized: .actionListTitle), isRoot: Bool = true) {
        _model = State(initialValue: model)
        self.title = title
        self.isRoot = isRoot
    }

    var body: some View {
        if isRoot {
            NavigationStack(path: $model.path) {
                screen
                    .appRouteDestinations()
            }
            .appRouteEnvironment(path: $model.path, onActionDeleted: { model.actionDeletedElsewhere(id: $0) })
            // S18에서 고치고 돌아오면 다시 부른다(목록이 다시 보임).
            .onChange(of: model.path.isEmpty) { _, isEmpty in
                if isEmpty { Task { await model.appear() } }
            }
        } else {
            // 부른 쪽 스택이 다시 보일 때마다 `onAppear`가 다시 불린다.
            screen
        }
    }

    private var screen: some View {
        Group {
            content
        }
        // 불러오는 중, 실패, 빈 상태, 목록 사이를 흐려지며 바꾼다. 같은 화면 안 단계다(SEO-209).
        .dsPhaseTransition(model.phase, model.emptyState != nil)
        // 빈 상태, 불러오는 중, 실패도 목록과 같은 회색 묶음 배경(다른 탭과 같게).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        // 빈 상태와 불러오는 중에도 서재·내 문장처럼 큰 제목을 같은 자리에 둔다(QA13-10, SEO-227).
        // 탭의 큰 제목은 윗줄 왼쪽(SEO-252). 안쪽 지정이 이기므로 아래 제목 모양 지정보다 먼저 붙인다.
        .tabTitle(title, isShown: isRoot)
        .navigationTitle(title)
        // 책 상세에서 연 목록은 작은 제목(IOS-28).
        .navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)
        .toolbar {
            // 세 탭 모두 윗줄 오른쪽에 설정 버튼. 사용 안내는 서재에만 둔다(SEO-252).
            if isRoot {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
                }
            }
        }
        .onAppear {
            Task { await model.appear() }
        }
        // 세션에서 해보기를 고르고 세션 화면이 닫히면 새 해보기를 받는다(세션 화면이 이 탭 위에 떴을 때도).
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed { Task { await model.dataDidChange() } }
        }
        .safeAreaInset(edge: .bottom) { banner }
        // 띠가 새로 뜨면 VoiceOver로 읽어 준다(설정 띠와 같은 방법). 같은 글이 이어져도 번호로 안다.
        .onChange(of: model.bannerSerial) {
            if let text = model.bannerText { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private func open(_ id: String) {
        if isRoot {
            model.open(id: id)
        } else {
            openInParent(.action(id))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .failed, .notFound:
            if let failure = model.failure {
                LoadFailedState(title: failure.title) { Task { await model.retry() } }
            }
        case .loaded:
            if let empty = model.emptyState {
                DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "checklist") {
                    // 빈 상태에서 다음 할 일로 잇는다(QA8-05). 독서 시작은 서재 아래 버튼이 맡는다.
                    if model.bookId == nil {
                        Button(String(localized: .actionListGoToLibrary)) { appModel.selectedTab = .library }
                            .dsSecondary()
                    }
                }
            } else {
                list
            }
        }
    }

    private var list: some View {
        List {
            Section {
                ForEach(model.todoRows) { row in
                    ActionRow(row: row, onOpen: { open(row.id) }) {
                        Task { await model.toggle(id: row.id) }
                    }
                    .task { await model.rowDidAppear(id: row.id) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { deleteButton(row.id) }
                }
                // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표(SEO-231).
                if model.isLoadingMore(.todo) { DSLoadingMoreRow() }
            } header: {
                DSSectionHeader(model.todoHeader)
            }
            Section {
                // 소제목 "해본 것" 아래 펼침 줄 "N개 보기 ⌄", 편 뒤에는 "접기 ⌃". 서재 다 읽은 책, 책 고르기와 같다(SEO-252).
                DSDisclosureRow(
                    model.doneToggleText,
                    isExpanded: model.isDoneExpanded,
                    copy: ActionListModel.disclosureCopy,
                    accessibilityLabel: model.doneHeader
                ) {
                    if model.isDoneExpanded {
                        model.collapseDone()
                    } else {
                        Task { await model.expandDone() }
                    }
                }
                ForEach(model.doneRows) { row in
                    ActionRow(row: row, onOpen: { open(row.id) }) {
                        Task { await model.toggle(id: row.id) }
                    }
                    .task { await model.rowDidAppear(id: row.id) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { deleteButton(row.id) }
                }
                if model.isLoadingMore(.done) { DSLoadingMoreRow() }
            } header: {
                DSSectionHeader(String(localized: .actionListDoneSection))
            }
        }
        .dsListBackground()
        .refreshable { await model.refresh() }
    }

    private func deleteButton(_ id: String) -> some View {
        Button(role: .destructive) {
            Task { await model.delete(id: id) }
        } label: {
            Label(String(localized: .actionListDelete), systemImage: "trash")
        }
    }

    /// 띠는 아래에서 올라오고 내려간다. 바깥 묶음이 띠 글의 바뀜을 움직여 목록 아래 여백도 함께 바뀐다.
    private var banner: some View {
        VStack(spacing: 0) {
            if let text = model.bannerText {
                UndoBanner(
                    text: text,
                    canUndo: model.canUndo,
                    onUndo: { Task { await model.undo() } },
                    onClose: voiceOverEnabled ? { model.dismissBanner() } : nil
                )
                .transition(DSTransition.rise)
            }
        }
        .dsAnimation(value: model.bannerText)
    }
}

/// 해보기 줄 하나. 왼쪽 동그라미가 체크, 체크하면 취소선. 모양은 `DSActionRow`가 그린다.
struct ActionRow: View {
    let row: ActionListModel.Row
    /// 줄을 누름. S18로 간다.
    let onOpen: () -> Void
    let onToggle: () -> Void

    var body: some View {
        DSActionRow(
            title: row.content,
            isDone: row.isDone,
            // 문장 본문은 본명조, "지운 문장" 안내는 시스템 글꼴(QA4-04).
            source: row.sourceText.map { DSActionRow.Source($0, isSentence: row.sourceIsSentence) },
            leadingMeta: row.bookTitle,
            trailingMeta: row.dateText,
            copy: .init(
                markDone: String(localized: .actionListMarkDone), markedDone: String(localized: .actionListMarkedDone)),
            onToggle: onToggle,
            onOpen: onOpen
        )
    }
}

/// 탭 바 위 띠(`v2-MyActionsUndo`). 지운 뒤에는 "실행 취소"가 붙는다.
struct UndoBanner: View {
    let text: String
    let canUndo: Bool
    let onUndo: () -> Void
    /// VoiceOver가 켜졌을 때만. 저절로 닫히지 않는 띠를 치운다.
    var onClose: (() -> Void)?

    var body: some View {
        DSToast(text) {
            if canUndo {
                Button(String(localized: .actionListUndo), action: onUndo)
                    .dsTextStyle(.itemTitle)
                    .dsText()
                    .padding(.trailing, DSSpacing.s2)
            }
            if let onClose {
                Button(String(localized: .actionListClose), systemImage: "xmark") { onClose() }
                    .labelStyle(.iconOnly)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.inkSecondary)
                    .padding(.trailing, DSSpacing.s2)
            }
        }
    }
}
