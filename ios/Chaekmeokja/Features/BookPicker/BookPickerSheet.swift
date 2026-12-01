import APIClient
import DesignSystem
import SwiftUI

/// 책 고르기 시트(`v2-BookPicker`). 서재 "독서 시작"이 연다.
struct BookPickerSheet: View {
    @State var model: BookPickerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // "새 책 추가"는 이 시트 안 스택에 책 추가를 쌓는다. 시트를 닫고 새 시트를 띄우지 않는다(SEO-209).
        NavigationStack(path: $model.path) {
            List {
                if let message = model.message {
                    Section {
                        Text(message)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                        // 읽는 책을 하나도 못 받았을 때만 "다시 해 보기"(SEO-230). 당겨서 새로 고침도 그대로 된다.
                        if model.isLoadFailed {
                            Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.retry() } }
                                .dsCapsule()
                        }
                    }
                }
                if let book = model.lastReadBook {
                    Section(String(localized: .bookPickerSectionLastRead)) { row(book) }
                }
                if !model.readingBooks.isEmpty {
                    Section(String(localized: .bookPickerSectionReading)) {
                        ForEach(model.readingBooks, id: \.id) { book in
                            row(book)
                                .task {
                                    if book.id == model.readingBooks.last?.id { await model.loadMoreReading() }
                                }
                        }
                        // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표(SEO-231).
                        if model.isLoadingMoreReading { DSLoadingMoreRow() }
                    }
                }
                if let header = model.finishedHeaderText {
                    Section {
                        // 서재 다 읽은 책, 해본 것과 같은 접고 펴는 줄. 펼치기만 한다.
                        DSDisclosureRow(
                            String(localized: .bookPickerSectionFinished),
                            count: String(localized: .bookPickerFinishedCount(model.finishedBookCount)),
                            isExpanded: model.isFinishedExpanded,
                            accessibilityLabel: header
                        ) {
                            Task { await model.expandFinished() }
                        }
                        if model.isFinishedExpanded {
                            ForEach(model.finishedBooks, id: \.id) { book in
                                row(book)
                                    .task {
                                        if book.id == model.finishedBooks.last?.id { await model.loadMoreFinished() }
                                    }
                            }
                            if model.isLoadingMoreFinished { DSLoadingMoreRow() }
                        }
                    }
                }
                if model.hasAddBookRow {
                    Section {
                        Button {
                            model.addNewBook()
                        } label: {
                            Label(String(localized: .bookPickerAddBook), systemImage: "plus")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .dsListBackground()
            .refreshable { await model.refresh() }
            .disabled(model.isStarting)
            .navigationTitle(String(localized: .bookPickerTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel(String(localized: .bookPickerClose))
                }
            }
            .navigationDestination(for: BookPickerModel.Route.self) { route in
                switch route {
                case .bookAdd:
                    if let bookAdd = model.bookAdd {
                        BookAddView(model: bookAdd, isPushed: true)
                    }
                }
            }
        }
        .task { await model.onAppear() }
    }

    private func row(_ book: Book) -> some View {
        Button {
            Task { await model.start(bookId: book.id) }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                BookCover(.s, title: book.title, paletteIndex: BookCoverPalette.index(for: book.id))
                Text(book.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if model.startingBookId == book.id {
                    // 누른 줄 오른쪽 돌림표. 목록은 시작이 끝날 때까지 꺼진다(SEO-231).
                    ProgressView()
                        .controlSize(.small)
                } else if let lastReadAt = book.lastReadAt {
                    Text(RelativeDay.text(for: lastReadAt, now: .now, timeZone: .current))
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            .frame(minHeight: DSSpacing.tapMin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
