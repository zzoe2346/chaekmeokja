import Foundation
import Testing

/// 남은 화면 문구를 모두 카탈로그로 옮겼는지(SEO-161). 화면 문구는 그대로다.
@Suite
struct CopyCatalogMoveTests {
    @Test(
        "SEO-161 V6 문구 예외 목록 → 화면 문구(allowlistScreenCopy) 0개, 남은 항목은 SignIn/·Push/ 밖이고 notScreenCopy 2개와 같음"
    )
    func allowlistHasNoScreenCopy() {
        #expect(CopySupport.allowlistScreenCopy.isEmpty, "\(CopySupport.allowlistScreenCopy.map(\.text))")
        for entry in CopySupport.allowlist {
            #expect(!CopySupport.isExemptFolder(entry.file), "\(entry.file)")
        }
        #expect(
            CopySupport.allowlist.map { "\($0.file)|\($0.text)" }
                == CopySupport.notScreenCopy.map { "\($0.file)|\($0.text)" })
        #expect(
            CopySupport.notScreenCopy.map { "\($0.file)|\($0.text)" } == [
                "Capture/CaptureModel.swift|사진을 저장하지 못함", "Library/LibraryView.swift|컴포넌트 보기",
            ])
    }

    @Test(
        "SEO-161 V7 옮긴 문구 98줄마다 → 카탈로그에 그 키가 있고 ko 값이 옛 글자와 같음(보간 셋은 %lld), 그 파일에 생성 심볼(.accountDeleteTitle 꼴)이 1번 이상, 주석 밖 문자열에 옛 글자 0번"
    )
    func movedCopyUsesCatalogKeys() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(Self.rows.count == 97)
        for row in Self.rows {
            if let problem = Self.catalogProblem(row, in: catalog) {
                Issue.record("\(problem)")
            }
            let source = try String(
                contentsOf: CopySupport.featuresURL.appendingPathComponent(row.file), encoding: .utf8)
            for problem in Self.sourceProblems(row, in: source) {
                Issue.record("\(problem)")
            }
        }
    }

    @Test(
        "SEO-161 V8 판정 도우미 대조군 → capture.close \"닫기\"는 카탈로그 통과 / 없는 키·다른 값은 거름, .captureClose를 쓰고 주석에만 \"닫기\"인 소스는 통과 / Button(\"닫기\")는 둘 다 거름, 심볼 이름 .accountDeleteTitle·.launchFailedTitle"
    )
    func helperControls() throws {
        let catalog = try CopySupport.loadCatalog()
        let close = Row("Capture/CaptureView.swift", "닫기", "capture.close")
        #expect(Self.catalogProblem(close, in: catalog) == nil)
        #expect(Self.catalogProblem(Row("Capture/CaptureView.swift", "닫기", "seo161.notAKey"), in: catalog) != nil)
        #expect(Self.catalogProblem(Row("Capture/CaptureView.swift", "닫아요", "capture.close"), in: catalog) != nil)

        #expect(Self.symbolName(for: "accountDelete.title") == ".accountDeleteTitle")
        #expect(Self.symbolName(for: "launch.failed.title") == ".launchFailedTitle")
        #expect(Self.symbolName(for: "library.bookAdd.addAndStart") == ".libraryBookAddAddAndStart")

        let moved = """
            // 옛 글자 "닫기"
            Button(String(localized: .captureClose)) {}
            """
        #expect(Self.sourceProblems(close, in: moved).isEmpty)
        let notMoved = """
            Button("닫기") {}
            """
        #expect(Self.sourceProblems(close, in: notMoved).count == 2)
    }

    // MARK: - 도우미

    struct Row {
        /// `Features/` 기준 경로.
        let file: String
        /// 소스에 적혀 있던 글자 그대로(보간 `\(n)` 포함).
        let old: String
        let key: String
        /// 카탈로그 ko 값. nil이면 `old`와 같다.
        let ko: String?

        init(_ file: String, _ old: String, _ key: String, ko: String? = nil) {
            self.file = file
            self.old = old
            self.key = key
            self.ko = ko
        }
    }

    /// 키의 점을 없애고 조각 첫 글자를 대문자로 이은 lowerCamel, 앞에 점(`launch.failed.title` → `.launchFailedTitle`).
    static func symbolName(for key: String) -> String {
        let parts = key.split(separator: ".").map(String.init)
        guard let first = parts.first else { return "." }
        return "." + first + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    /// 카탈로그에 키가 없거나 ko 값이 다르면 그 까닭.
    static func catalogProblem(_ row: Row, in catalog: CopySupport.Catalog) -> String? {
        guard let values = catalog.koValues[row.key] else { return "\(row.key): 카탈로그에 없음" }
        let expected = row.ko ?? row.old
        guard values == [expected] else { return "\(row.key): ko 값 \(values), 기대 \(expected)" }
        return nil
    }

    /// 소스에 생성 심볼이 없거나 주석 밖 문자열에 옛 글자가 남았으면 그 까닭들.
    static func sourceProblems(_ row: Row, in source: String) -> [String] {
        var problems: [String] = []
        let symbol = symbolName(for: row.key)
        if !source.contains(symbol) {
            problems.append("\(row.file): \(symbol) 없음")
        }
        if CopySupport.literals(in: source).contains(where: { $0.text == row.old }) {
            problems.append("\(row.file): 옛 글자 \(row.old) 남음")
        }
        return problems
    }

    /// Features/ 기준 파일, 옛 글자, 카탈로그 키(SEO-161 표).
    static let rows: [Row] = [
        Row("AccountDelete/DeleteReasonView.swift", "계정 지우기", "accountDelete.title"),
        Row(
            "AccountDelete/DeleteReasonView.swift", "계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요",
            "accountDelete.warningBody"),
        Row("AccountDelete/DeleteReasonView.swift", "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요", "accountDelete.afterDeleteBody"),
        Row("AccountDelete/DeleteReasonView.swift", "취소", "accountDelete.cancel"),
        Row("AccountDelete/DeleteReasonView.swift", "계속", "accountDelete.continue"),
        Row("AccountDelete/DeleteReasonView.swift", "계정을 지울까요?", "accountDelete.confirmTitle"),
        Row("AccountDelete/DeleteReasonView.swift", "지우기", "accountDelete.confirmDelete"),
        Row("ActionDetail/ActionDetailEditSheet.swift", "해보기 고치기", "actionDetail.edit"),
        Row("ActionDetail/ActionDetailEditSheet.swift", "취소", "actionDetail.editCancel"),
        Row("ActionDetail/ActionDetailEditSheet.swift", "고친 내용을 버릴까요?", "actionDetail.discardTitle"),
        Row("ActionDetail/ActionDetailEditSheet.swift", "고친 내용 버리기", "actionDetail.discardConfirm"),
        Row("ActionDetail/ActionDetailModel.swift", "이 해보기를 찾지 못했어요", "actionDetail.notFound", ko: "지운 해보기예요"),
        Row("ActionDetail/ActionDetailView.swift", "더 보기", "actionDetail.more"),
        Row("ActionDetail/ActionDetailView.swift", "해보기 고치기", "actionDetail.edit"),
        Row("ActionDetail/ActionDetailView.swift", "해보기 지우기", "actionDetail.delete"),
        Row("ActionDetail/ActionDetailView.swift", "이 해보기를 지울까요?", "actionDetail.deleteTitle"),
        Row("ActionDetail/ActionDetailView.swift", "해볼 것과 해본 것 목록에서 빠져요", "actionDetail.deleteBody"),
        Row("ActionSuggest/ActionEditSheet.swift", "고친 내용을 버릴까요?", "actionSuggest.discardTitle"),
        Row("ActionSuggest/ActionEditSheet.swift", "고친 내용 버리기", "actionSuggest.discardConfirm"),
        Row("ActionSuggest/ActionSuggestView.swift", "닫기", "actionSuggest.close"),
        Row("ActionSuggest/ActionSuggestView.swift", "건너뛰기", "actionSuggest.skip"),
        Row("Actions/ActionListModel.swift", "아직 해볼 것이 없어요", "actionList.emptyTitle"),
        Row("Actions/ActionListView.swift", "서재로 가기", "actionList.goToLibrary"),
        Row("Actions/ActionListView.swift", "지우기", "actionList.delete"),
        Row("Actions/ActionListView.swift", "닫기", "actionList.close"),
        Row("Agreement/AgreementView.swift", "취소", "agreement.cancel"),
        Row("Agreement/AgreementView.swift", "올리는 중인 사진이 있어요", "agreement.uploadingTitle"),
        Row(
            "Agreement/AgreementView.swift", "책먹자를 쓰려면 아래 내용에 동의해 주세요", "agreement.header",
            ko: "인생문장을 쓰려면 아래 내용에 동의해 주세요"),
        Row("Agreement/AgreementView.swift", "모두 동의해요", "agreement.agreeAll"),
        Row("Agreement/AgreementView.swift", "이용약관에 동의해요", "agreement.agreeTerms", ko: "이용약관 동의"),
        Row("Agreement/AgreementView.swift", "필수", "agreement.required"),
        Row("Agreement/AgreementView.swift", "이용약관 보기", "agreement.viewTerms"),
        Row("Agreement/AgreementView.swift", "개인정보 처리방침에 동의해요", "agreement.agreePrivacy", ko: "개인정보 처리방침 동의"),
        Row("Agreement/AgreementView.swift", "개인정보 처리방침 보기", "agreement.viewPrivacy"),
        Row("BookDetail/BookDetailModel.swift", "이 책을 찾지 못했어요", "bookDetail.notFound", ko: "지운 책이에요"),
        Row("BookDetail/BookDetailView.swift", "더 보기", "bookDetail.more"),
        Row("BookDetail/BookDetailView.swift", "접기", "bookDetail.collapse"),
        Row("BookDetail/BookEditSheet.swift", "취소", "bookDetail.editCancel"),
        Row("BookDetail/BookEditSheet.swift", "고친 내용을 버릴까요?", "bookDetail.discardTitle"),
        Row("BookDetail/BookEditSheet.swift", "고친 내용 버리기", "bookDetail.discardConfirm"),
        Row("BookPicker/BookPickerSheet.swift", "책 추가", "bookPicker.addBook"),
        Row("BookPicker/BookPickerSheet.swift", "닫기", "bookPicker.close"),
        Row("Capture/CaptureView.swift", "설정 열기", "capture.openSettings"),
        Row("Capture/CaptureView.swift", "카메라를 켤 수 없어요", "capture.cameraUnavailable"),
        Row("Capture/CaptureView.swift", "닫기", "capture.close"),
        Row("Capture/CaptureView.swift", "완료", "capture.done"),
        Row("Guide/GuideSheet.swift", "닫기", "guide.close"),
        Row("Guide/GuideSheet.swift", #"4장 중 \(page + 1)번째"#, "guide.pagePosition", ko: "4장 중 %lld번째"),
        Row("HighlightDetail/HighlightDetailView.swift", "문장", "highlight.navigationTitle"),
        Row("HighlightDetail/HighlightDetailView.swift", "더 보기", "highlight.more"),
        Row("HighlightDetail/HighlightDetailView.swift", "문장 고치기", "highlight.editText"),
        Row("HighlightDetail/HighlightDetailView.swift", "쪽수 고치기", "highlight.changePage"),
        Row("HighlightDetail/HighlightEditSheet.swift", "문장 고치기", "highlight.editText"),
        Row("HighlightDetail/HighlightEditSheet.swift", "취소", "highlight.editCancel"),
        Row("HighlightDetail/HighlightEditSheet.swift", "고친 내용을 버릴까요?", "highlight.discardTitle"),
        Row("HighlightDetail/HighlightEditSheet.swift", "고친 내용 버리기", "highlight.discardConfirm"),
        Row("HighlightDetail/PhotoViewer.swift", "닫기", "highlight.photoClose"),
        Row("Launch/LaunchFailedView.swift", "연결하지 못했어요", "launch.failed.title"),
        Row("Launch/UpdateRequiredView.swift", "이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요", "launch.update.message"),
        Row("Library/BookAddView.swift", "책 추가", "library.bookAdd.title"),
        Row("Library/BookAddView.swift", "취소", "library.bookAdd.cancel"),
        Row("Library/BookAddView.swift", "적은 내용을 버릴까요?", "library.bookAdd.discardTitle"),
        Row("Library/BookAddView.swift", "추가하고 독서 시작", "library.bookAdd.addAndStart"),
        Row("Library/LibraryModel.swift", #"\(remaining)장 보기"#, "library.pendingRemaining", ko: "사진 %lld장 보기"),
        Row("Library/LibraryModel.swift", "마치기만 남음", "library.pendingFinishOnly"),
        Row("Library/LibraryModel.swift", "추가하고 독서 시작", "library.bookAdd.addAndStart"),
        Row("Library/LibraryView.swift", "가이드", "library.guide"),
        Row("Library/LibraryView.swift", "설정", "library.settings"),
        Row("Library/LibraryView.swift", "접기", "library.collapse"),
        Row("Library/LibraryView.swift", "이 책으로 독서 시작", "library.startDuplicate"),
        Row("MySentences/BookFilterSheet.swift", "닫기", "mySentences.bookFilterClose"),
        Row("MySentences/MySentencesModel.swift", "아직 남긴 문장이 없어요", "mySentences.emptyTitle"),
        Row("MySentences/MySentencesView.swift", "서재로 가기", "mySentences.goToLibrary"),
        Row("Reading/ReadingView.swift", "책에 집중해 보세요", "reading.tipFocus"),
        Row("Reading/ReadingView.swift", "표시한 쪽을 찍어 두세요", "reading.tipCapture"),
        Row("Reading/ReadingView.swift", "끝나면 문장을 뽑아 정리해요", "reading.tipAfter"),
        Row("Review/ReviewView.swift", "닫기", "review.close"),
        Row("Review/ReviewView.swift", "사진을 올리고 있어요", "review.empty.uploadingTitle"),
        Row("Review/ReviewView.swift", "소화 중이에요", "review.digesting", ko: "표시한 문장을 찾고 있어요"),
        Row(
            "Review/ReviewView.swift", #"이 페이지의 다른 문장 \(photo.otherSentenceCount)개 더 보기"#, "review.otherSentences",
            ko: "이 페이지의 다른 문장 %lld개 더 보기"),
        Row("Review/ReviewView.swift", "이 사진에서 남길 문장에서 빠져요", "review.deletePhotoBody"),
        Row("Review/ReviewView.swift", "나누기", "review.split"),
        Row("Review/ReviewView.swift", "묶기", "review.merge"),
        Row("Review/ReviewView.swift", "접기", "review.collapse"),
        Row("Review/ReviewView.swift", "직접 입력", "review.tagManual"),
        Row("Review/ReviewView.swift", "문장 고치기", "review.editTitle"),
        Row("Review/ReviewView.swift", "고친 내용을 버릴까요?", "review.discardTitle"),
        Row("Review/ReviewView.swift", "고친 내용 버리기", "review.discardConfirm"),
        Row("ReviewCard/ReviewCardView.swift", "닫기", "reviewCard.dismiss"),
        Row("Settings/SettingsView.swift", "설정", "settings.title"),
        Row("Settings/SettingsView.swift", "오늘의 문장 알림 받기", "settings.reminderToggle"),
        Row("Settings/SettingsView.swift", "오늘의 문장 알림", "settings.reminderHeader"),
        Row("Settings/SettingsView.swift", "다시 로그인하면 남긴 문장을 그대로 볼 수 있어요", "settings.logoutFooter"),
        Row("Settings/SettingsView.swift", "계정 지우기", "settings.deleteAccount"),
        Row("Shared/ErrorText.swift", "인터넷에 연결되어 있지 않아요", "error.offline"),
        Row("Shared/ErrorText.swift", "다시 해 보기", "error.retry"),
        Row("Shared/ErrorText.swift", "잠시 뒤에 다시 해 주세요", "error.retryLater"),
    ]
}
