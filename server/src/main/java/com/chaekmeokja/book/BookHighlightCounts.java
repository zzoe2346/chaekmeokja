package com.chaekmeokja.book;

import java.util.Collection;
import java.util.Map;

/**
 * 책마다 남긴 문장 수({@code GET /books} 항목의 {@code highlightCount}, LIB-01). highlight가 구현한다. 순환을 피하려고 받는 쪽인
 * book이 둔다. 구현이 없으면 모두 0이다.
 */
public interface BookHighlightCounts {

    /** 그 사용자의 {@code confirmed}이고 지우지 않은 문장 수, 책 내부 ID별. 문장이 없는 책은 빠진다 */
    Map<Long, Integer> countByBook(long userId, Collection<Long> bookIds);
}
