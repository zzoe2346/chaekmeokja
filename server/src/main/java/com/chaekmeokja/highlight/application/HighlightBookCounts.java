package com.chaekmeokja.highlight.application;

import com.chaekmeokja.book.BookHighlightCounts;
import java.util.Collection;
import java.util.Map;
import org.springframework.stereotype.Component;

/** {@code GET /books} 항목의 문장 수(LIB-01). book이 둔 인터페이스를 {@link HighlightService}로 구현한다 */
@Component
class HighlightBookCounts implements BookHighlightCounts {

    private final HighlightService highlights;

    HighlightBookCounts(HighlightService highlights) {
        this.highlights = highlights;
    }

    @Override
    public Map<Long, Integer> countByBook(long userId, Collection<Long> bookIds) {
        return highlights.countByBook(userId, bookIds);
    }
}
