package com.chaekmeokja.highlight.application;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import java.time.Clock;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 문장 지우기(MY-05). {@code deleted_at}만 쓰고 행과 임베딩 작업은 그대로 둔다.
 */
@Service
public class HighlightDeleteService {

    private final HighlightRepository highlights;

    private final HighlightQueryService queries;

    private final Clock clock;

    HighlightDeleteService(HighlightRepository highlights, HighlightQueryService queries, Clock clock) {
        this.highlights = highlights;
        this.queries = queries;
        this.clock = clock;
    }

    /**
     * 지운다. 이미 지웠으면 아무것도 바꾸지 않는다(지운 시각 그대로).
     *
     * @throws BusinessException 남의 것·없는 것·dismissed는 404
     */
    @Transactional
    public void delete(String userPublicId, String highlightPublicId) {
        long userId = queries.userId(userPublicId);
        Highlight h = highlights
                .findByPublicIdAndUserIdAndReviewStatus(highlightPublicId, userId, "confirmed")
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        highlights.markDeleted(h.id(), clock.instant());
    }
}
