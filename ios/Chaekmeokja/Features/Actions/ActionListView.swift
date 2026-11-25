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
    /// 이 화면이 보낸 데이터 바뀜 알림의 표시. 자기 알림은 듣지 않는다.
    @State private var changeOrigin = UUID()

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
        // 빈 상태, 불러오는 중, 실패도 목록과 같은 회색 묶음 배경(다른 탭과 같게).
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        .navigationTitle(title)
        // 탭 첫 화면은 큰 제목, 책 상세에서 연 목록은 작은 제목(IOS-28).
        .navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)
        // 빈 상태와 불러오는 중에도 서재·내 문장처럼 제목 그림을 둔다(QA13-10).
        .tabObject(title: title, isShown: isRoot) { CheckBadgeObject() }
        .onAppear {
            model.onChange = { [appModel, changeOrigin] in appModel.publish($0, origin: changeOrigin) }
            Task { await model.appear() }
        }
        // 다른 화면이나 다른 탭에서 해보기, 문장, 책을 바꾸면 다시 받는다(복습 카드 시트처럼 `onAppear`가 다시 불리지 않는 때).
        .onDataChange(origin: changeOrigin) { _ in
            Task { await model.dataDidChange() }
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
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed, .notFound:
            if let failure = model.failure {
                ContentUnavailableView {
                    Label(failure.title, systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure.detail ?? "")
                } actions: {
                    Button(String(localized: .actionListRetry)) { Task { await model.retry() } }
                        .dsPrimary()
                }
            }
        case .loaded:
            if let empty = model.emptyState {
                ContentUnavailableView {
                    Label(empty.title, systemImage: "checklist")
                } description: {
                    Text(empty.detail ?? "")
                } actions: {
                    // 빈 상태에서 다음 할 일로 잇는다(QA8-05). 독서 시작은 서재 아래 버튼이 맡는다.
                    if model.bookId == nil {
                        Button("서재로 가기") { appModel.selectedTab = .library }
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
            Section(model.todoHeader) {
                ForEach(model.todoRows) { row in
                    ActionRow(row: row, onOpen: { open(row.id) }) {
                        Task { await model.toggle(id: row.id) }
                    }
                    .task { await model.rowDidAppear(id: row.id) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { deleteButton(row.id) }
                }
            }
            Section {
                Button {
                    if model.isDoneExpanded {
                        model.collapseDone()
                    } else {
                        Task { await model.expandDone() }
                    }
                } label: {
                    HStack {
                        Text(.actionListDoneSection)
                            .foregroundStyle(DSColor.ink)
                        Spacer()
                        Text(model.doneCountText)
                            .monospacedDigit()
                            .foregroundStyle(DSColor.inkSecondary)
                        Image(systemName: model.isDoneExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
                .accessibilityLabel(model.doneHeader)
                .accessibilityValue(
                    model.isDoneExpanded
                        ? String(localized: .actionListExpanded) : String(localized: .actionListCollapsed))
                ForEach(model.doneRows) { row in
                    ActionRow(row: row, onOpen: { open(row.id) }) {
                        Task { await model.toggle(id: row.id) }
                    }
                    .task { await model.rowDidAppear(id: row.id) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { deleteButton(row.id) }
                }
            }
        }
        .refreshable { await model.refresh() }
    }

    private func deleteButton(_ id: String) -> some View {
        Button(role: .destructive) {
            Task { await model.delete(id: id) }
        } label: {
            Label("지우기", systemImage: "trash")
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let text = model.bannerText {
            UndoBanner(
                text: text,
                canUndo: model.canUndo,
                onUndo: { Task { await model.undo() } },
                onClose: voiceOverEnabled ? { model.dismissBanner() } : nil
            )
        }
    }
}

/// 해보기 줄 하나. 왼쪽 동그라미가 체크, 체크하면 취소선.
struct ActionRow: View {
    let row: ActionListModel.Row
    /// 줄을 누름. S18로 간다.
    let onOpen: () -> Void
    let onToggle: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.s1) {
            // 동그라미는 첫 줄 높이에 두고, 누르는 자리는 44pt 네모로 넓힌다.
            Button(action: onToggle) {
                DSCheckMark(isOn: row.isDone)
                    // 체크하면 동그라미가 체크로 바뀌며 튄다(SF Symbols 효과).
                    .symbolEffect(.bounce, value: row.isDone)
                    .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin, alignment: .topLeading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: row.isDone) { _, new in new }
            .accessibilityLabel(
                row.isDone ? String(localized: .actionListMarkedDone) : String(localized: .actionListMarkDone))
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(row.content)
                    .font(.body.weight(.semibold))
                    .strikethrough(row.isDone)
                    .foregroundStyle(row.isDone ? DSColor.inkSecondary : DSColor.ink)
                if let source = row.sourceText {
                    // 문장 본문은 본명조, "지운 문장" 안내는 시스템 글꼴(QA4-04).
                    Group {
                        if row.sourceIsSentence {
                            Text(source).sentenceStyle(.footnote)
                        } else {
                            Text(source).font(.footnote)
                        }
                    }
                    .foregroundStyle(DSColor.inkSecondary)
                    .lineLimit(1)
                }
                // 가장 큰 글자에서 한 줄에 들어가지 않으면 위아래로 놓는다(QA13-14).
                ViewThatFits(in: .horizontal) {
                    HStack {
                        Text(row.bookTitle ?? "")
                        Spacer()
                        Text(row.dateText)
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        Text(row.bookTitle ?? "")
                        Text(row.dateText)
                    }
                }
                .font(.caption)
                .foregroundStyle(DSColor.inkTertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, DSSpacing.s1)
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
                    .font(.subheadline.weight(.semibold))
                    .dsText()
                    .padding(.trailing, DSSpacing.s2)
            }
            if let onClose {
                Button("닫기", systemImage: "xmark") { onClose() }
                    .labelStyle(.iconOnly)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DSColor.inkSecondary)
                    .padding(.trailing, DSSpacing.s2)
            }
        }
    }
}
