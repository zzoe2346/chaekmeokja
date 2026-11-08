import SwiftUI

/// 탭 3개. 서재는 `LibraryView`, 문장은 `MySentencesView`, 해보기는 그 화면 폴더가 채울 때까지 빈 상태다.
struct MainTabView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var appModel = appModel
        TabView(selection: $appModel.selectedTab) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    content(for: tab)
                }
            }
        }
    }

    @ViewBuilder
    private func content(for tab: MainTab) -> some View {
        switch tab {
        case .library:
            LibraryView(
                model: LibraryModel(
                    libraryAPI: appModel.libraryAPI,
                    cache: appModel.libraryCache,
                    userID: appModel.userID ?? "",
                    isSignedIn: { [appModel] in appModel.state == .main },
                    booksAPI: appModel.booksAPI,
                    bookAddAPI: appModel.bookAddAPI,
                    bookTitleMaxLength: appModel.config?.bookTitleMaxLength,
                    bookAuthorMaxLength: appModel.config?.bookAuthorMaxLength
                )
            )
        case .highlights:
            NavigationStack { MySentencesView() }
        case .actions:
            ComingSoonView(title: tab.title)
        }
    }
}

/// 아직 채우지 않은 탭.
struct ComingSoonView: View {
    let title: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: "hourglass", description: Text("곧 볼 수 있어요"))
                .navigationTitle(title)
        }
    }
}
