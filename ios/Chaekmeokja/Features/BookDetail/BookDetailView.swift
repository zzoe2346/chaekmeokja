import APIClient
import DesignSystem
import SwiftUI

/// 책 상세(S15). 모양은 `v2-BookDetail`, `v2-LoadError` 보드. 서재 스택에 쌓인다.
struct BookDetailView: View {
    let id: String
    @Environment(AppModel.self) private var appModel
    @Environment(\.openHighlight) private var openRoute
    @State private var model: BookDetailModel?
    /// 처음 보인 뒤 다시 보이면(S18 등에서 돌아옴) 해보기 칸을 다시 부른다.
    @State private var hasAppeared = false

    var body: some View {
        Group {
            if let model {
                BookDetailContent(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model =
                self.model
                ?? BookDetailModel(
                    id: id,
                    bookDetailAPI: appModel.bookDetailAPI,
                    highlightsAPI: appModel.highlightsAPI,
                    actionsAPI: appModel.actionsAPI,
                    openRoute: openRoute
                )
            self.model = model
            await model.onAppear()
        }
        .onAppear {
            if hasAppeared, let model {
                Task { await model.returnedFromAction() }
            }
            hasAppeared = true
        }
    }
}

private struct BookDetailContent: View {
    let model: BookDetailModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notFound:
            ContentUnavailableView {
                Label(model.notFoundMessage ?? "", systemImage: "questionmark.circle")
            } actions: {
                Button("돌아가기") { dismiss() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label(model.failureMessage ?? "", systemImage: "exclamationmark.triangle")
            } description: {
                Text("잠시 뒤에 다시 해 주세요")
            } actions: {
                Button("다시 해 보기") { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        List {
            header
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            if model.showsSessions {
                Section("독서 기록") {
                    ForEach(model.sessionRows) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.dateText)
                                Text(row.highlightCountText)
                                    .font(.footnote)
                                    .foregroundStyle(DSColor.inkSecondary)
                            }
                            Spacer()
                            Text(row.readTimeText)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                    if let limit = model.sessionsLimitText {
                        Text(limit)
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
            }
            if model.showsHighlights {
                Section("이 책의 문장") {
                    ForEach(model.highlightRows) { row in
                        Button {
                            model.selectHighlight(id: row.id)
                        } label: {
                            twoLineRow(row.text, row.pageText)
                        }
                        .buttonStyle(.plain)
                    }
                    if let all = model.allHighlightsText {
                        NavigationLink(all) {
                            MySentencesView(bookId: model.id)
                                .toolbar(.hidden, for: .tabBar)
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                }
            }
            if model.showsActions {
                Section("이 책의 해보기") {
                    ForEach(model.actionRows) { row in
                        Button {
                            model.selectAction(id: row.id)
                        } label: {
                            twoLineRow(row.content, row.statusText)
                        }
                        .buttonStyle(.plain)
                    }
                    if let all = model.allActionsText {
                        NavigationLink(all) {
                            BookActionListView(bookId: model.id, title: model.title)
                        }
                        .foregroundStyle(Color.accentColor)
                    }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .bottom, spacing: 14) {
            // 표지 API가 없어 회색 자리로 둔다.
            RoundedRectangle(cornerRadius: 4)
                .fill(DSColor.surfaceSunken)
                .frame(width: 64, height: 88)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.statusChipText)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                Text(model.title)
                    .font(.title2.weight(.bold))
                if let author = model.authorText {
                    Text(author)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 8)
    }

    private func twoLineRow(_ title: String, _ detail: String?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .foregroundStyle(DSColor.ink)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

/// "해보기 N개 모두 보기": S14 목록 화면을 이 책으로 거른 것. 머리는 책 제목, 탭 바 없음.
struct BookActionListView: View {
    let bookId: String
    let title: String
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ActionListView(
            model: ActionListModel(actionsAPI: appModel.actionsAPI, bookId: bookId),
            title: title,
            isRoot: false
        )
        .toolbar(.hidden, for: .tabBar)
    }
}
