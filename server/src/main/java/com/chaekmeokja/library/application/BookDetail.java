package com.chaekmeokja.library.application;

import java.util.List;
import java.util.Map;

import com.chaekmeokja.book.BookSummary;
import com.chaekmeokja.session.EndedSession;

/**
 * 책 상세에 모은 값({@code GET·PATCH /books/{bookId}}, LIB-04).
 *
 * @param sessions 끝난 세션, 최근 순으로 최대 {@code book-detail-sessions-limit}개
 * @param sessionTotal 끝난 세션 전체 수
 * @param actionCount 저장한 해보기 수, 지운 것 빼고(action)
 * @param highlightCount 남긴 문장 수, 지운 것과 dismissed 빼고(highlight)
 * @param sessionHighlightCounts 세션 공개 ID별 문장 수. 없는 세션은 0
 */
public record BookDetail(BookSummary book, List<EndedSession> sessions, long sessionTotal, int actionCount,
		int highlightCount, Map<String, Integer> sessionHighlightCounts) {
}
