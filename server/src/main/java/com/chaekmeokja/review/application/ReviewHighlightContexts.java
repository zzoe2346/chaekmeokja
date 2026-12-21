package com.chaekmeokja.review.application;

import com.chaekmeokja.highlight.HighlightContexts;
import com.chaekmeokja.review.domain.PageSentence;
import com.chaekmeokja.review.domain.PageSentenceRepository;
import java.util.List;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** AI로 고치기의 맥락 문장을 페이지 문장에서 읽는다(MY-05). highlight가 둔 인터페이스를 구현한다 */
@Component
class ReviewHighlightContexts implements HighlightContexts {

    private final PageSentenceRepository sentences;

    ReviewHighlightContexts(PageSentenceRepository sentences) {
        this.sentences = sentences;
    }

    @Override
    @Transactional(readOnly = true)
    public List<String> around(long imageId, int start, int end, int n) {
        return sentences.findByImageIdAndIdxBetweenOrderByIdxAsc(imageId, Math.max(0, start - n), end + n).stream()
                .filter(s -> s.idx() < start || s.idx() > end)
                .map(PageSentence::rawText)
                .toList();
    }
}
