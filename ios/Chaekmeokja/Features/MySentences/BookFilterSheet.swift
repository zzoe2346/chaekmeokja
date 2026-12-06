import DesignSystem
import SwiftUI

/// 책 고르기 시트("책으로 보기"). 모양은 `v2-MySentencesA` 보드.
struct BookFilterSheet: View {
    @Bindable var model: MySentencesModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    row(model.allBooksOption)
                }
                Section(String(localized: .mySentencesBookFilterRecentSection)) {
                    ForEach(model.bookOptions) { option in
                        row(option)
                    }
                    // 찾는 책이 하나도 없으면 한 줄(SEO-231).
                    if let empty = model.bookSearchEmptyText {
                        Text(empty)
                            .dsTextStyle(.body)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
            }
            .dsListBackground()
            .searchable(text: $model.bookSearchText, prompt: String(localized: .mySentencesBookFilterSearchPrompt))
            .navigationTitle(String(localized: .mySentencesBookFilterTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { model.isBookSheetPresented = false }
                        .accessibilityLabel(String(localized: .mySentencesBookFilterClose))
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ option: MySentencesModel.BookOption) -> some View {
        Button {
            Task { await model.selectBook(option.bookId) }
        } label: {
            HStack(spacing: DSSpacing.s3) {
                // 책 줄 앞에 작은 표지. "모든 책"은 표지 없음(SEO-231).
                if option.bookId != nil {
                    BookCover(.s, title: option.title, paletteIndex: option.paletteIndex, imageURL: option.coverURL)
                }
                Text(option.title)
                    .foregroundStyle(DSColor.ink)
                Spacer()
                Text(option.countText)
                    .foregroundStyle(DSColor.inkSecondary)
                if option.bookId == model.bookId {
                    Image(systemName: "checkmark")
                        .foregroundStyle(.tint)
                }
            }
        }
    }
}
