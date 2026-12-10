import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 빈 탭과 가장 큰 글자의 줄(`2026-11-16-ios-qa13-polish` 10, 14).
/// 내 문장 도구를 숨기는 조건은 화면 모델로, 빈 상태 틀·탭 제목 그림·줄 배치는 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct EmptyAndLargeTextTests {
    private typealias Fixtures = MySentencesFixtures

    @Test(
        """
        MY-01 V13 문장 0개, 검색어 없음, 책 거르기 없음 → 빈 상태 "아직 남긴 문장이 없어요", showsTools false \
        / 문장 0개지만 검색어 있음 → showsTools true, "찾는 문장이 없어요" / 1개 → showsTools true. \
        대조군: 한 책으로 거른 0개 → showsTools true, MySentencesView.swift가 showsTools를 씀
        """
    )
    func mySentencesHidesToolsOnlyWhenNothingSaved() async throws {
        // 문장 0개, 검색어 없음, 책 거르기 없음
        let emptyAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let empty = MySentencesFilterHarness(highlightsAPI: emptyAPI)
        await empty.model.onAppear()

        #expect(emptyAPI.calls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
        #expect(empty.model.bookId == nil)
        #expect(empty.model.rows.isEmpty)
        #expect(empty.model.emptyState?.title == "아직 남긴 문장이 없어요")
        #expect(empty.model.showsTools == false)

        // 같은 0개에서 검색어 있음 → 찾지 못함 안내와 도구
        await empty.model.searchTextChanged("없는낱말")

        #expect(emptyAPI.calls.last == HighlightListCall(bookId: nil, query: "없는낱말", cursor: nil))
        #expect(empty.model.rows.isEmpty)
        #expect(empty.model.emptyState?.title == "찾는 문장이 없어요")
        #expect(empty.model.showsTools == true)

        // 문장 1개
        let oneAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page(Fixtures.highlights(from: 1, count: 1))))
        let one = MySentencesFilterHarness(highlightsAPI: oneAPI)
        await one.model.onAppear()

        #expect(one.model.rows.count == 1)
        #expect(one.model.emptyState == nil)
        #expect(one.model.showsTools == true)

        // 대조군: 책 거르기가 있으면 0개여도 도구를 그린다.
        let filteredAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let filtered = MySentencesFilterHarness(highlightsAPI: filteredAPI, bookId: "bk_A")
        await filtered.model.onAppear()

        #expect(filteredAPI.calls == [HighlightListCall(bookId: "bk_A", query: nil, cursor: nil)])
        #expect(filtered.model.rows.isEmpty)
        #expect(filtered.model.emptyState?.title == "이 책에 남긴 문장이 없어요")
        #expect(filtered.model.showsTools == true)
    }
}
