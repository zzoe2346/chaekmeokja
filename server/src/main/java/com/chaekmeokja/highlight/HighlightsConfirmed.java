package com.chaekmeokja.highlight;

import java.util.List;

/**
 * 문장을 확정했다(되짚어 보기 완료, REV-12). {@link Highlights#confirm}이 부른 쪽(review 완료) 트랜잭션 안에서 낸다. 기록되는 이벤트라
 * ({@code event_publication}, ADR 0013) 커밋 뒤 받는 쪽이 실패해도 남고 다시 보낸다. 받는 쪽은 highlight의 임베딩 작업 등록이다(MY-04).
 * <p>
 * review의 {@code ReviewCompleted}를 highlight가 받으면 highlight가 review에 기대 순환이 되어(review가 이미 highlight를 부른다), 문장을
 * 확정하는 highlight가 자기 이벤트를 낸다. 문장 글은 싣지 않는다(데이터노출).
 *
 * @param userId 사용자의 내부 ID
 * @param sessionId 세션의 내부 ID
 * @param highlightIds 확정한({@code confirmed}) 문장의 내부 ID
 */
public record HighlightsConfirmed(long userId, long sessionId, List<Long> highlightIds) {
}
