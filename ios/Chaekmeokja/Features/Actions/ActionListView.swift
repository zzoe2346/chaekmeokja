import APIClient
import DesignSystem
import SwiftUI

/// 해보기(S14). 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해보기 탭은 이 화면을 제 `NavigationStack` 안에 둔다.
struct ActionListView: View {
    @State private var model: ActionListModel

    init(model: ActionListModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        content
            .navigationTitle("해보기")
            .onAppear { Task { await model.appear() } }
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
                    ActionRow(row: row) { Task { await model.toggle(id: row.id) } }
                        .task { await model.rowDidAppear(id: row.id) }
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
                    ActionRow(row: row) { Task { await model.toggle(id: row.id) } }
                        .task { await model.rowDidAppear(id: row.id) }
                }
            }
        }
        .refreshable { await model.refresh() }
    }

    @ViewBuilder
    private var banner: some View {
        if let text = model.bannerText {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.ink)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(.regularMaterial, in: Capsule())
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

/// 해보기 줄 하나. 왼쪽 동그라미가 체크, 체크하면 취소선.
struct ActionRow: View {
    let row: ActionListModel.Row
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
        }
        .padding(.vertical, 4)
    }
}
