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
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
                if let book = model.lastReadBook {
                    Section("마지막으로 읽은 책") { row(book) }
                }
                if !model.readingBooks.isEmpty {
                    Section("읽는 중") {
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
                        Button {
                            Task { await model.expandFinished() }
                        } label: {
                            HStack {
                                Text("다 읽은 책")
                                Spacer()
                                Text(header.replacingOccurrences(of: "다 읽은 책 ", with: ""))
                                    .foregroundStyle(DSColor.inkSecondary)
                                    .monospacedDigit()
                                Image(systemName: model.isFinishedExpanded ? "chevron.up" : "chevron.down")
                                    .foregroundStyle(DSColor.inkTertiary)
                            }
                        }
                        .foregroundStyle(DSColor.ink)
                        .accessibilityLabel(header)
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
                            Label("책 추가", systemImage: "plus")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .refreshable { await model.refresh() }
            .disabled(model.isStarting)
            .navigationTitle("어떤 책을 읽을까요?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel("닫기")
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
                    .font(.headline)
                    .foregroundStyle(DSColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let lastReadAt = book.lastReadAt {
                    Text(RelativeDay.text(for: lastReadAt, now: .now, timeZone: .current))
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
