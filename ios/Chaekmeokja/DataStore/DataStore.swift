import APIClient
import Foundation
import Observation

/// 서버 데이터(문장, 책, 해보기, 서재)를 갖는 곳 하나(ADR 0038). 앱 루트가 만들고 `.environment`로 내린다.
///
/// 화면 모델은 화면 상태(로딩, 저장 중, 에러 문구, 입력)만 갖고, 데이터는 여기서 ID로 읽는다.
/// 고치기·지우기 응답으로 여기를 바로 고치면 그것을 보이는 화면이 다시 받지 않고 바뀐다.
/// 도메인별 코드는 `DataStore+Highlights.swift`처럼 파일을 나눈다. 앱이 켜져 있는 동안의 메모리 캐시다.
@MainActor
@Observable
final class DataStore {
    // MARK: 문장 (DataStore+Highlights.swift)

    /// 받은 문장(목록 모양). 지운 문장은 빠진다.
    var highlights: [String: Highlight] = [:]
    /// 상세를 받은 문장의 사진과 해보기 줄.
    var highlightExtras: [String: HighlightExtras] = [:]
    /// 지운 문장. 지운 뒤 늦게 온 목록 응답이 되살리지 않게, 서재처럼 따로 받은 목록이 거르게 둔다.
    var deletedHighlightIds: Set<String> = []
    /// 문장 수를 다시 받아야 하는 책. 서버가 세는 값이라 앱이 고치지 않는다(ADR 0038).
    var staleHighlightCountBookIds: Set<String> = []
    /// 쪽수를 바꾼 횟수. 쪽수는 사진 단위라 같은 사진의 다른 문장도 서버에서 바뀌는데, 앱은 그 문장을 모른다.
    /// 문장 목록을 보이는 화면은 이 값이 바뀌었으면 다시 보일 때 다시 받는다.
    var highlightPageVersion = 0
    /// 문장 수를 "오래됨"으로 둔 횟수. 같은 책에서 문장을 또 지워도 오르므로, 책별 문장 수를 보이는 화면은
    /// 이 값이 바뀌었으면 다시 보일 때 다시 받는다.
    var highlightCountVersion = 0

    // MARK: 책 (DataStore+Books.swift)

    /// 받은 책(목록 모양). 상세만 받은 책도 상세 값으로 넣는다. 지운 책은 빠진다.
    var books: [String: Book] = [:]
    /// 상세를 받은 책.
    var bookDetails: [String: BookDetail] = [:]
    /// 지운 책. 지운 뒤 늦게 온 목록 응답이 되살리지 않게, 서재처럼 따로 받은 목록이 거르게 둔다.
    var deletedBookIds: Set<String> = []

    // MARK: 해보기 (DataStore+Actions.swift)

    /// 받은 해보기. 지운 해보기는 빠진다.
    var actions: [String: Action] = [:]
    /// 지운 해보기. 지운 뒤 늦게 온 목록 응답이 되살리지 않게, 문장 상세의 해보기 줄이 거르게 둔다.
    var deletedActionIds: Set<String> = []
    /// 책으로 걸러 받은 해보기의 책(해보기 ID → 책 ID). 책을 지우면 그 책의 해보기를 함께 뺀다.
    var actionBookIds: [String: String] = [:]

    // MARK: 서재 (DataStore+Library.swift)

    /// 서재(`GET /library`)로 받은 읽는 책.
    var libraryBooks: [String: Library.ReadingBook] = [:]
    /// 서재로 받은 최근 문장.
    var libraryHighlights: [String: Library.RecentHighlight] = [:]
    /// 서재로 받은 오늘의 문장.
    var libraryTodayHighlights: [String: Library.ReviewHighlight] = [:]

    // MARK: 늦은 응답

    /// 요청마다 올리는 번호. 값마다 마지막으로 쓴 요청 번호를 두고, 그보다 앞서 시작한 요청의 응답은 버린다.
    @ObservationIgnored private var requestNumber = 0
    @ObservationIgnored var writtenNumbers: [String: Int] = [:]

    @ObservationIgnored let highlightsAPI: any HighlightsAPI
    @ObservationIgnored let highlightDetailAPI: any HighlightDetailAPI
    @ObservationIgnored let highlightEditAPI: any HighlightEditAPI
    @ObservationIgnored let booksAPI: any BooksAPI
    @ObservationIgnored let allBooksAPI: any AllBooksAPI
    @ObservationIgnored let bookDetailAPI: any BookDetailAPI
    @ObservationIgnored let bookEditAPI: any BookEditAPI
    @ObservationIgnored let actionsAPI: any ActionsAPI
    @ObservationIgnored let highlightFeelingAPI: any HighlightFeelingAPI

    init(
        highlightsAPI: any HighlightsAPI = NoHighlightsAPI(),
        highlightDetailAPI: any HighlightDetailAPI = NoHighlightDetailAPI(),
        highlightEditAPI: any HighlightEditAPI = NoHighlightEditAPI(),
        booksAPI: any BooksAPI = NoBooksAPI(),
        allBooksAPI: any AllBooksAPI = NoAllBooksAPI(),
        bookDetailAPI: any BookDetailAPI = NoBookDetailAPI(),
        bookEditAPI: any BookEditAPI = NoBookEditAPI(),
        actionsAPI: any ActionsAPI = NoActionsAPI(),
        highlightFeelingAPI: any HighlightFeelingAPI = NoHighlightFeelingAPI()
    ) {
        self.highlightFeelingAPI = highlightFeelingAPI
        self.highlightsAPI = highlightsAPI
        self.highlightDetailAPI = highlightDetailAPI
        self.highlightEditAPI = highlightEditAPI
        self.booksAPI = booksAPI
        self.allBooksAPI = allBooksAPI
        self.bookDetailAPI = bookDetailAPI
        self.bookEditAPI = bookEditAPI
        self.actionsAPI = actionsAPI
    }

    /// 로그아웃. 다른 사용자의 문장 본문, 책, 해보기, 서재 줄이 메모리에 남지 않게 모두 비운다. (위험: 데이터노출)
    func clear() {
        highlights = [:]
        highlightExtras = [:]
        deletedHighlightIds = []
        staleHighlightCountBookIds = []
        highlightPageVersion = 0
        highlightCountVersion = 0
        books = [:]
        bookDetails = [:]
        deletedBookIds = []
        actions = [:]
        deletedActionIds = []
        actionBookIds = [:]
        libraryBooks = [:]
        libraryHighlights = [:]
        libraryTodayHighlights = [:]
        writtenNumbers = [:]
        // 비우기 전에 시작한 요청이 늦게 와도 쓰지 않게 번호를 올린다.
        clearedNumber = nextRequestNumber()
    }

    /// 마지막 `clear()` 때의 번호. 그 전에 시작한 요청의 응답은 쓰지 않는다.
    @ObservationIgnored private(set) var clearedNumber = 0

    /// 요청을 시작할 때 받는다.
    func nextRequestNumber() -> Int {
        requestNumber += 1
        return requestNumber
    }

    /// `number`로 시작한 요청이 `key`를 써도 되는지. 되면 그 번호를 적는다.
    func claim(_ key: String, number: Int) -> Bool {
        guard number > clearedNumber, number >= (writtenNumbers[key] ?? 0) else { return false }
        writtenNumbers[key] = number
        return true
    }
}

/// 상세에만 있는 칸.
struct HighlightExtras: Equatable {
    var photoId: String?
    var actions: [HighlightAction]
    /// 내 감상. 남기지 않았으면 nil.
    var feeling: HighlightFeeling?
}
