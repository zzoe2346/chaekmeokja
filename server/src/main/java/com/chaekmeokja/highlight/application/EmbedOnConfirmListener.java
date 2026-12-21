package com.chaekmeokja.highlight.application;

import com.chaekmeokja.highlight.HighlightsConfirmed;
import com.chaekmeokja.highlight.domain.Highlight;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.job.JobQueue;
import org.springframework.modulith.events.ApplicationModuleListener;
import org.springframework.stereotype.Component;

/**
 * 확정한 문장마다 임베딩 작업을 넣는다(MY-04). 완료 트랜잭션이 커밋된 뒤 새 트랜잭션에서 돈다. 실패하면 이벤트 기록이
 * 끝나지 않은 채 남고, 다시 보내면 다시 돈다. 같은 이벤트가 다시 와도 기다리는 작업은 문장마다 하나다({@code ON CONFLICT DO NOTHING}).
 */
@Component
class EmbedOnConfirmListener {

    private static final String CONFIRMED = "confirmed";

    private final HighlightRepository highlights;

    private final JobQueue jobs;

    EmbedOnConfirmListener(HighlightRepository highlights, JobQueue jobs) {
        this.highlights = highlights;
        this.jobs = jobs;
    }

    @ApplicationModuleListener
    void on(HighlightsConfirmed event) {
        highlights.findAllById(event.highlightIds()).stream()
                .filter(h -> CONFIRMED.equals(h.reviewStatus()))
                .map(Highlight::id)
                .forEach(jobs::enqueueEmbedHighlight);
    }
}
