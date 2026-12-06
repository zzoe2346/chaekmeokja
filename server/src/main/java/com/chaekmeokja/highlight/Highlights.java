package com.chaekmeokja.highlight;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * 다른 모듈이 내 문장을 만들고 읽는 공개 인터페이스. review가 되짚어 보기 완료에서 문장을 확정한다(REV-12).
 * 부른 쪽 트랜잭션에 함께 묶인다.
 */
public interface Highlights {

	/** 행을 순서대로 만든다. 돌려주는 목록은 넣은 순서와 같다 */
	List<SavedHighlight> confirm(List<NewHighlight> highlights);

	/** 그 세션의 {@code confirmed} 문장, 만든 순서(내부 ID 순). 마친 세션의 완료 응답을 다시 만들 때 쓴다 */
	List<SavedHighlight> forSession(long sessionId);

	/** 그 세션의 {@code confirmed} 문장 중 지우지 않은 것, 만든 순서(내부 ID 순). 해보기 제안의 입력이다(ACT-01) */
	List<HighlightText> confirmedOf(long sessionId);

	/** 그 사용자가 처음 {@code confirmed} 문장을 만든 세션의 내부 ID(지운 문장도 센다, ACT-06). 없으면 빈 값 */
	Optional<Long> firstConfirmedSessionId(long userId);

	/** 내부 ID의 문장을 쪽수와 함께. 지운 문장도 준다(출처는 남는다). 없는 ID는 빠진다 */
	List<HighlightRef> refs(Collection<Long> highlightIds);

	/** 그 사용자가 최근에 남긴 문장({@code confirmed}이고 지우지 않은 것) 최대 {@code limit}개, 최근 순(LIB-01 서재) */
	List<RecentHighlight> recent(long userId, int limit);

	/** 책 내부 ID별 문장 수({@code confirmed}이고 지우지 않은 것). 문장이 없는 책은 빠진다(LIB-01·04) */
	Map<Long, Integer> countByBook(long userId, Collection<Long> bookIds);

	/** 세션 내부 ID별 문장 수. 규칙은 {@link #countByBook}과 같다(LIB-04 책 상세의 세션 줄) */
	Map<Long, Integer> countBySession(long userId, Collection<Long> sessionIds);

	/**
	 * 오늘의 복습 후보(reminder, P-RVW-03): 그 사용자의 {@code confirmed}이고 지우지 않은 문장 중 {@code createdBefore} 전에 남긴 것.
	 * 순서는 정하지 않는다(고르는 쪽이 정한다)
	 */
	List<ReviewCandidate> reviewCandidates(long userId, Instant createdBefore);

	/**
	 * 오늘의 복습 카드·푸시의 문장(reminder·library). 그 사용자의 문장만 주고, 지웠거나 {@code confirmed}가 아닌 것은
	 * {@code active = false}로 준다. 없거나 남의 문장은 빠진다
	 */
	List<ReviewHighlight> forReview(long userId, Collection<Long> highlightIds);


	/**
	 * {@code [from, to)} 안에 남긴 내 문장(confirmed, 지우지 않음)의 책·시각·울림. 기록 탭의 달별 기록이 쓴다.
	 */
	List<HighlightStamp> stamps(long userId, Instant from, Instant to);

}
