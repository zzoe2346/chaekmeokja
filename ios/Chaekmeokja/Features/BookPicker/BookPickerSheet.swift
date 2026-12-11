import APIClient
import DesignSystem
import SwiftUI

/// 책 고르기 시트(`v2-BookPicker`). 서재 "독서 시작"이 연다.
struct BookPickerSheet: View {
    @State var model: BookPickerModel
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var appModel
    /// 이 시트에서 책 더하기 안내를 닫았다(기기 저장소는 관찰되지 않는다).
    @State private var addTipClosed = false

    var body: some View {
        // "새 책 추가"는 이 시트 안 스택에 책 추가를 쌓는다. 시트를 닫고 새 시트를 띄우지 않는다.
        NavigationStack(path: $model.path) {
            List {
                if let message = model.message {
                    Section {
                        DSCardTitle(String(localized: .bookPickerSectionLastRead))
                        Text(message)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                        // 읽는 책을 하나도 못 받았을 때만 "다시 해 보기". 당겨서 새로 고침도 그대로 된다.
                        if model.isLoadFailed {
                            Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.retry() } }
                                .dsCapsule()
                        }
                    }
                }
                if let book = model.lastReadBook, book.id != sampleBookId {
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
                if !readingBooks.isEmpty {
                    Section {
                        DSCardTitle(String(localized: .bookPickerSectionReading))
                        ForEach(readingBooks, id: \.id) { book in
                            row(book)
                                .task {
                                    if book.id == readingBooks.last?.id { await model.loadMoreReading() }
                                }
                        }
                        // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표.
                        if model.isLoadingMoreReading { DSLoadingMoreRow() }
                    }
                }
                if let header = model.finishedHeaderText {
                    Section {
                        DSCardTitle(String(localized: .bookPickerSectionFinished))
                        // 서재와 같이 소제목 "다 읽은 책" 아래 펼침 줄 "N권 보기", 편 뒤에는 "접기".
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
                // 책 추가는 오른쪽 위 버튼 하나. 목록 끝 줄로 두지 않는다.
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
        .overlay { addTip }
        .task { await model.onAppear() }
    }

    /// 온보딩 예시 책. 체험용이라 고를 책으로 보이지 않는다(예시 책으로 독서를 시작하지 않게).
    private var sampleBookId: String? { appModel.onboardingStore.sampleBookId }

    private var readingBooks: [Book] { model.readingBooks.filter { $0.id != sampleBookId } }

    // MARK: 책 더하기 안내

    /// 읽는 책이 예시 책뿐이면 처음 한 번 오른쪽 위 책 더하기 버튼을 비춘다(온보딩).
    private var showsAddTip: Bool {
        guard !addTipClosed, model.path.isEmpty, model.hasAddBookRow,
            let sampleId = appModel.onboardingStore.sampleBookId,
            !appModel.onboardingStore.hasSeen(.bookAdd)
        else { return false }
        let ids = model.readingBooks.map(\.id) + [model.lastReadBook?.id].compactMap { $0 }
        return !ids.isEmpty && ids.allSatisfy { $0 == sampleId }
    }

    /// 바 버튼은 시스템이 그려 전역 자리를 믿을 수 없다. 서재 + 안내처럼 시트 오른쪽 위에서 떨어진 거리로 비춘다.
    @ViewBuilder
    private var addTip: some View {
        if showsAddTip {
            GeometryReader { proxy in
                let frame = proxy.frame(in: .global)
                let size = Self.barButtonSize
                let button = CGRect(
                    x: frame.maxX - Self.barButtonTrailing - size, y: frame.minY + Self.barButtonTop,
                    width: size, height: size)
                DSCoachMark(
                    hole: button.insetBy(dx: -2, dy: -2), cornerRadius: size / 2 + 2, holeMode: .intercept,
                    onHoleTap: { closeAddTip(add: true) },
                    tapPoint: CGPoint(x: button.midX, y: button.midY)
                ) {
                    DSCoachTip(
                        title: String(localized: .tipBookAddTitle), message: String(localized: .tipBookAddBody),
                        skipTitle: String(localized: .coachSkip), onSkip: { closeAddTip(add: false) }
                    ) {
                        Button(String(localized: .tipBookAddButton)) { closeAddTip(add: true) }
                            .dsPrimary()
                    }
                }
            }
            .ignoresSafeArea()
            .transition(DSTransition.fade)
        }
    }

    /// 시트 바의 오른쪽 위 원 버튼 지름과 시트 오른쪽·위에서 떨어진 거리(iOS 26 시트).
    static let barButtonSize: CGFloat = 44
    static let barButtonTrailing: CGFloat = 16
    static let barButtonTop: CGFloat = 16

    private func closeAddTip(add: Bool) {
        appModel.onboardingStore.markSeen(.bookAdd)
        DSMotion.perform { addTipClosed = true }
        if add { model.addNewBook() }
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
                    // 누른 줄 오른쪽 돌림표. 목록은 시작이 끝날 때까지 꺼진다.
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
