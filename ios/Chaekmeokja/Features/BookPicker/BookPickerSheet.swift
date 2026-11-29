import APIClient
import DesignSystem
import SwiftUI

/// 책 고르기 시트(`v2-BookPicker`). 서재 "독서 시작"이 연다.
struct BookPickerSheet: View {
    @State var model: BookPickerModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let message = model.message {
                    Section {
                        Text(message)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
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
        }
        .task { await model.onAppear() }
    }

    private func row(_ book: Book) -> some View {
        Button {
            Task { await model.start(bookId: book.id) }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                Text(book.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let lastReadAt = book.lastReadAt {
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
