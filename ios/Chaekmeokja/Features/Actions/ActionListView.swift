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

    init(model: ActionListModel, title: String = "해보기", isRoot: Bool = true) {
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
        content
            // 빈 상태, 불러오는 중, 실패도 목록과 같은 회색 묶음 배경(다른 탭과 같게).
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
            .navigationTitle(title)
            // 탭 첫 화면은 큰 제목, 책 상세에서 연 목록은 작은 제목(IOS-28).
            .navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)
            .onAppear { Task { await model.appear() } }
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
        case .failed:
            if let failure = model.failure {
                ContentUnavailableView {
                    Label(failure.title, systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure.detail ?? "")
                } actions: {
                    Button("다시 해 보기") { Task { await model.retry() } }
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
                        Text("해본 것")
                            .foregroundStyle(DSColor.ink)
                        Spacer()
                        Text(model.doneHeader.replacingOccurrences(of: "해본 것 ", with: ""))
                            .monospacedDigit()
                            .foregroundStyle(DSColor.inkSecondary)
                        Image(systemName: model.isDoneExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
                .accessibilityLabel(model.doneHeader)
                .accessibilityValue(model.isDoneExpanded ? "펼침" : "접힘")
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
        .tabObject(title: title, isShown: isRoot) { CheckBadgeObject() }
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
        HStack(alignment: .top, spacing: 4) {
            // 동그라미는 첫 줄 높이에 두고, 누르는 자리는 44pt 네모로 넓힌다.
            Button(action: onToggle) {
                Image(systemName: row.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    // 체크하면 동그라미가 체크로 바뀌며 튄다(SF Symbols 효과).
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: row.isDone)
                    .foregroundStyle(row.isDone ? DSColor.brand : DSColor.inkSecondary)
                    .frame(minWidth: 44, minHeight: 44, alignment: .topLeading)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .sensoryFeedback(.success, trigger: row.isDone) { _, new in new }
            .accessibilityLabel(row.isDone ? "해본 것으로 표시됨" : "해본 것으로 표시")
            VStack(alignment: .leading, spacing: 3) {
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
                HStack {
                    Text(row.bookTitle ?? "")
                    Spacer()
                    Text(row.dateText)
                }
                .font(.caption)
                .foregroundStyle(DSColor.inkTertiary)
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onOpen)
            .accessibilityAddTraits(.isButton)
        }
        .padding(.vertical, 4)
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
        HStack {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.ink)
            Spacer()
            if canUndo {
                Button("실행 취소", action: onUndo)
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
        .padding(.leading, 20)
        .padding(.trailing, 8)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .accessibilityElement(children: .contain)
    }
}
