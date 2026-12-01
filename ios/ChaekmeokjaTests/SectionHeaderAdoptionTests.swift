import Foundation
import Testing

/// 탭과 상세·시트·세션 화면의 소제목이 모두 `DSSectionHeader` 하나를 쓰고, 입력·설정 화면 머리는 그대로인지(SEO-252).
/// 옛 소제목 모양은 `SectionHeaderSource.oldHeaderCount`로 센다(주석 뺀 소스).
@Suite
struct SectionHeaderAdoptionTests {
    @Test(
        """
        SEO-252 V12 내 문장·해보기 소제목 → MySentencesView에 DSSectionHeader(model.header), \
        ActionListView에 DSSectionHeader(model.todoHeader) 1번 이상, 두 파일 옛 소제목 모양 0개. \
        대조군: 같은 셈이 Section(model.todoHeader)와 header 안 Text(model.header)를 찾음
        """
    )
    func tabListsUseSectionHeader() throws {
        let sentences = try SectionHeaderSource.code("MySentences/MySentencesView.swift")
        #expect(DSSource.count(of: "DSSectionHeader(model.header)", in: sentences) >= 1)
        #expect(SectionHeaderSource.oldHeaderCount(in: sentences) == 0)

        let actions = try SectionHeaderSource.code("Actions/ActionListView.swift")
        #expect(DSSource.count(of: "DSSectionHeader(model.todoHeader)", in: actions) >= 1)
        #expect(SectionHeaderSource.oldHeaderCount(in: actions) == 0)

        // 대조군: 지금 두 화면의 머리 모양을 센다.
        #expect(SectionHeaderSource.oldHeaderCount(in: "Section(model.todoHeader) { rows }") == 1)
        let oldHeader = """
            Section { rows } header: {
                ViewThatFits(in: .horizontal) {
                    HStack { Text(model.header); Spacer(); bookChip }
                }
            }
            """
        #expect(SectionHeaderSource.oldHeaderCount(in: oldHeader) == 1)
    }

    @Test(
        """
        SEO-252 V15 소제목으로 바꾸는 표의 화면 → 옛 소제목 모양 0개(FeelingSection은 칸 이름 subtitle 정의 1개만), \
        DSSectionHeader( 1번 이상, 건드리지 않는 곳 밖 다른 Features 파일도 0개. \
        대조군: 건드리지 않는 곳에서는 옛 모양을 찾고 꺾쇠 그림은 세지 않음
        """
    )
    func screensUseSectionHeader() throws {
        for file in Self.changed {
            let code = try SectionHeaderSource.code(file)
            #expect(DSSource.callCount(of: "DSSectionHeader", in: code) >= 1, "\(file)")
        }

        // 감상 칸: "내 감상" 머리는 부품으로, 울림·감정·한 줄 감상 칸 이름(subtitle)은 그대로.
        let feeling = try SectionHeaderSource.code(Self.feelingSection)
        #expect(SectionHeaderSource.oldHeaderCount(in: feeling) == 1)
        let subtitle = try SectionHeaderSource.body(after: "func subtitle(", in: feeling)
        #expect(SectionHeaderSource.oldHeaderCount(in: subtitle) == 1)
        let feelingHeaders = SectionHeaderSource.headerBlocks(in: feeling)
        #expect(feelingHeaders.count >= 1)
        #expect(feelingHeaders.allSatisfy { DSSource.callCount(of: "Text", in: $0) == 0 }, "\(feelingHeaders)")

        let files = try SectionHeaderSource.featureFiles()
        #expect(files.count >= 30)
        var remaining: [String] = []
        var unchangedOld = 0
        for file in files where file != Self.feelingSection {
            let count = SectionHeaderSource.oldHeaderCount(in: try SectionHeaderSource.code(file))
            if SectionHeaderSource.isUnchanged(file) {
                unchangedOld += count
            } else if count > 0 {
                remaining.append("\(file) \(count)")
            }
        }
        #expect(remaining == [])

        // 대조군: 같은 셈이 건드리지 않는 화면의 머리와 칸 이름을 찾는다.
        #expect(unchangedOld >= 10)
        // 대조군: 글자가 아닌 꺾쇠 그림은 소제목이 아니다.
        let chevron = """
            Image(systemName: "chevron.right")
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.inkTertiary)
            """
        #expect(SectionHeaderSource.oldHeaderCount(in: chevron) == 0)
        let label = """
            Text(model.header)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.inkSecondary)
            """
        #expect(SectionHeaderSource.oldHeaderCount(in: label) == 1)
    }

    @Test(
        """
        SEO-252 V16 설정·책 추가·책 고치기·문장 고치기·책으로 거르기·계정 지우기 이유·감상 단계 칸 이름·해보기 제안 안내·\
        되짚어 보기 묶기·찍기·동의 → DSSectionHeader( 0번, 머리 있는 10개 파일은 옛 모양 그대로 1개 이상. \
        대조군: LibraryView에는 DSSectionHeader( 5번 이상
        """
    )
    func formsKeepTheirHeaders() throws {
        let files = try SectionHeaderSource.featureFiles().filter(SectionHeaderSource.isUnchanged)
        #expect(files.count >= 13)
        for file in files {
            let code = try SectionHeaderSource.code(file)
            #expect(DSSource.callCount(of: "DSSectionHeader", in: code) == 0, "\(file)")
        }
        for file in Self.keptHeaders {
            let code = try SectionHeaderSource.code(file)
            #expect(SectionHeaderSource.oldHeaderCount(in: code) >= 1, "\(file)")
        }

        // 대조군: 탭 화면은 바뀐다.
        let library = try SectionHeaderSource.code("Library/LibraryView.swift")
        #expect(DSSource.callCount(of: "DSSectionHeader", in: library) >= 5)
    }

    @Test(
        """
        SEO-252 V19 해보기 상세 → DSSectionHeader(model.header) 1번 이상이고 actionCard 몸에는 model.header 0번(카드 밖), \
        옛 소제목 모양 0개. 대조군: 같은 읽기가 카드 안 녹색 머리 모양에서 model.header를 찾음
        """
    )
    func actionDetailHeaderOutsideCard() throws {
        let code = try SectionHeaderSource.code("ActionDetail/ActionDetailView.swift")
        #expect(DSSource.count(of: "DSSectionHeader(model.header)", in: code) >= 1)
        let card = try SectionHeaderSource.body(after: "private var actionCard: some View", in: code)
        #expect(DSSource.count(of: "model.header", in: card) == 0)
        #expect(SectionHeaderSource.oldHeaderCount(in: code) == 0)

        // 대조군
        let old = """
            private var actionCard: some View {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text(model.header)
                        .dsTextStyle(.sectionTitle)
                        .foregroundStyle(DSColor.brand)
                    Text(model.content)
                }
                .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
            }
            """
        let oldCard = try SectionHeaderSource.body(after: "private var actionCard: some View", in: old)
        #expect(DSSource.count(of: "model.header", in: oldCard) == 1)
    }

    @Test(
        """
        SEO-252 V20 책 고르기 다 읽은 책 → .bookPickerSectionFinished가 DSSectionHeader( 식 안에 있고 \
        DSDisclosureRow( 식에는 없음, 옛 소제목 모양 0개. 대조군: 같은 읽기가 옛 펼침 줄 이름에서 찾음
        """
    )
    func bookPickerFinishedHeader() throws {
        let code = try SectionHeaderSource.code("BookPicker/BookPickerSheet.swift")
        let headers = MovedCopy.calls(named: "DSSectionHeader", in: code)
        #expect(headers.contains { $0.contains(".bookPickerSectionFinished") }, "\(headers)")
        let rows = MovedCopy.calls(named: "DSDisclosureRow", in: code)
        #expect(rows.count >= 1)
        #expect(rows.allSatisfy { !$0.contains(".bookPickerSectionFinished") }, "\(rows)")
        #expect(SectionHeaderSource.oldHeaderCount(in: code) == 0)

        // 대조군
        let old = """
            DSDisclosureRow(
                String(localized: .bookPickerSectionFinished),
                count: String(localized: .bookPickerFinishedCount(model.finishedBookCount)),
                isExpanded: model.isFinishedExpanded
            ) { expand() }
            """
        let oldRows = MovedCopy.calls(named: "DSDisclosureRow", in: old)
        #expect(oldRows.contains { $0.contains(".bookPickerSectionFinished") })
    }

    private static let feelingSection = "Feeling/FeelingSection.swift"

    /// 소제목을 `DSSectionHeader`로 바꾸는 화면(이슈 표). 감상 칸(`FeelingSection`)은 따로 본다.
    private static let changed = [
        "Library/LibraryView.swift", "MySentences/MySentencesView.swift", "Actions/ActionListView.swift",
        "BookDetail/BookDetailView.swift", "HighlightDetail/HighlightDetailView.swift",
        "ActionDetail/ActionDetailView.swift", "ReviewCard/ReviewCardView.swift", "BookPicker/BookPickerSheet.swift",
        "Summary/SummaryView.swift", feelingSection,
    ]

    /// 옛 머리·칸 이름·안내 글자를 그대로 두는 화면.
    private static let keptHeaders = [
        "Settings/SettingsView.swift", "Library/BookAddView.swift", "BookDetail/BookEditSheet.swift",
        "HighlightDetail/HighlightEditSheet.swift", "MySentences/BookFilterSheet.swift",
        "AccountDelete/DeleteReasonView.swift", "Agreement/AgreementView.swift", "Feeling/FeelingStepView.swift",
        "ActionSuggest/ActionSuggestView.swift", "Review/ReviewView.swift",
    ]
}
