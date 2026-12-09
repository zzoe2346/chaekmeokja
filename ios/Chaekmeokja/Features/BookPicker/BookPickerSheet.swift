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
                        DSCardTitle(String(localized: .bookPickerSectionLastRead))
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
                    Section {
                        row(book)
                    }
                }
                if let onDefer = model.onDefer {
                    Section {
                        Button(action: onDefer) {
                            HStack(spacing: DSSpacing.s3) {
                                Image(systemName: "tray.and.arrow.down")
                                    .foregroundStyle(DSColor.action)
                                    .frame(width: DSSpacing.s6)
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(.scanDeferTitle)
                                        .dsTextStyle(.itemTitle)
                                        .foregroundStyle(DSColor.ink)
                                    Text(.scanDeferNote)
                                        .dsTextStyle(.meta)
                                        .foregroundStyle(DSColor.inkSecondary)
                                }
                                Spacer(minLength: DSSpacing.s2)
                            }
                            .frame(minHeight: DSSpacing.tapMin)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !model.readingBooks.isEmpty {
                    Section {
                        DSCardTitle(String(localized: .bookPickerSectionReading))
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
                        DSCardTitle(String(localized: .bookPickerSectionFinished))
                        // 서재와 같이 소제목 "다 읽은 책" 아래 펼침 줄 "N권 보기", 편 뒤에는 "접기"(SEO-252, SEO-256).
                        DSDisclosureRow(
                            model.finishedToggleText,
                            isExpanded: model.isFinishedExpanded,
                            accessibilityLabel: header
                        ) {
                            if model.isFinishedExpanded {
                                model.collapseFinished()
                            } else {
                                Task { await model.expandFinished() }
                            }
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
            }
            .dsListBackground()
            .refreshable { await model.refresh() }
            .disabled(model.isStarting)
            .navigationTitle(model.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel(String(localized: .bookPickerClose))
                }
                // 책 추가는 오른쪽 위 버튼 하나(SEO-256). 목록 끝 줄로 두지 않는다.
                if model.hasAddBookRow {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            model.addNewBook()
                        } label: {
                            Label(String(localized: .bookPickerAddBook), systemImage: "plus")
                        }
                    }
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
                BookCover(.s, title: book.title, paletteIndex: book.paletteIndex, imageURL: book.coverUrl)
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

extension Book {
    /// 색 표지 칸. 책 ID로 늘 같다.
    fileprivate var paletteIndex: Int { BookCoverPalette.index(for: id) }
}
