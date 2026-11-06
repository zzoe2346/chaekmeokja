package com.chaekmeokja.review;

import java.util.List;

/**
 * 되짚어 보기를 마쳤다(REV-12, ADR 0013). 완료 트랜잭션 안에서 나간다. 받는 쪽(임베딩, 해보기, 복습)은 각 기능 폴더가 더한다.
 * 문장 글은 싣지 않는다(데이터노출).
 *
 * @param userId 사용자의 내부 ID
 * @param sessionId 세션의 내부 ID
 * @param highlightIds 확정한({@code confirmed}) 문장의 내부 ID
 */
public record ReviewCompleted(long userId, long sessionId, List<Long> highlightIds) {
}
