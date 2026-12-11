import APIClient
import DesignSystem
import SwiftUI

/// 제목 칸 옆 검색 버튼. 누를 때만 책 찾기를 부른다. 찾는 중에는 돌림표.
struct BookSearchButton: View {
    let search: BookSearchModel
    let query: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // 돋보기와 돌림표를 겹쳐 두어, 찾는 동안에도 버튼 크기와 제목 칸 너비가 그대로다.
            ZStack {
                Image(systemName: "magnifyingglass")
                    .opacity(search.isSearching ? 0 : 1)
                ProgressView()
                    .opacity(search.isSearching ? 1 : 0)
            }
        }
        .buttonStyle(.borderless)
        .disabled(!search.canSearch(query))
        .accessibilityLabel(String(localized: .libraryAddSearchButton))
    }
}

/// 책 찾기 결과 칸. 찾은 책이 있으면 줄을, 한 권도 없으면 안내 한 줄을 보인다.
struct BookSearchResults: View {
    let search: BookSearchModel
    let onPick: (FoundBook) -> Void

    var body: some View {
        if !search.results.isEmpty {
            Section {
                DSCardTitle(String(localized: .libraryAddSearchHeader))
                ForEach(search.results) { book in
                    Button {
                        onPick(book)
                    } label: {
                        FoundBookRow(book: book)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else if search.isEmpty {
            Section {
                Text(.libraryAddSearchEmpty)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
    }
}

/// 책 검색 결과 한 줄: 작은 표지, 제목, 저자와 출판사.
private struct FoundBookRow: View {
    let book: FoundBook

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            BookCover(
                .s, title: book.title, paletteIndex: BookCoverPalette.index(for: book.id), imageURL: book.coverUrl)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(book.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                    .lineLimit(2)
                if !byline.isEmpty {
                    Text(byline)
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.inkSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    private var byline: String {
        ([book.authors.joined(separator: ", ")] + [book.publisher ?? ""]).filter { !$0.isEmpty }.joined(
            separator: "  ")
    }
}
