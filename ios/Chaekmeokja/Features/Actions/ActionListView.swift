import APIClient
import DesignSystem
import SwiftUI

/// 해보기(S14). 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해보기 탭의 뿌리. 제 `NavigationStack`을 갖는다.
struct ActionListView: View {
    @State private var model: ActionListModel

    init(model: ActionListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                .navigationTitle("해보기")
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path, onActionDeleted: { model.actionDeletedElsewhere(id: $0) })
        .onAppear { Task { await model.appear() } }
        // S18에서 고치고 돌아오면 다시 부른다(목록이 다시 보임).
        .onChange(of: model.path.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.appear() } }
        }
        .safeAreaInset(edge: .bottom) { banner }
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
                    ActionRow(row: row, onOpen: { model.open(id: row.id) }) {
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
                    ActionRow(row: row, onOpen: { model.open(id: row.id) }) {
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
            Label("삭제", systemImage: "trash")
        }
    }

    @ViewBuilder
    private var banner: some View {
        if let text = model.bannerText {
            UndoBanner(text: text, canUndo: model.canUndo) { Task { await model.undo() } }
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
        HStack(alignment: .top, spacing: 12) {
            Button(action: onToggle) {
                Image(systemName: row.isDone ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(row.isDone ? Color.accentColor : DSColor.inkSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isDone ? "해본 것으로 표시됨" : "해본 것으로 표시")
            VStack(alignment: .leading, spacing: 3) {
                Text(row.content)
                    .font(.body.weight(.semibold))
                    .strikethrough(row.isDone)
                    .foregroundStyle(row.isDone ? DSColor.inkSecondary : DSColor.ink)
                if let source = row.sourceText {
                    Text(source)
                        .font(.footnote)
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

    var body: some View {
        HStack {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.ink)
            Spacer()
            if canUndo {
                Button("실행 취소", action: onUndo)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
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
