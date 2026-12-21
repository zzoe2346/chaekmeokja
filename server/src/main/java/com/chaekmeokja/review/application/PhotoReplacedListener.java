package com.chaekmeokja.review.application;

import com.chaekmeokja.photo.PhotoReplaced;
import com.chaekmeokja.review.domain.PageSentenceRepository;
import com.chaekmeokja.review.domain.ReviewDraftRepository;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;

/**
 * 다시 찍기로 바뀐 사진의 페이지 문장과 임시 저장을 지운다(REV-08, R2). 다시 찍기 등록 트랜잭션 안에서 받으므로 실패하면 다시 찍기도
 * 되돌아간다. 확정 문장은 마친 세션에만 있고 마친 세션은 다시 찍히지 않는다(SESSION_CLOSED).
 */
@Component
class PhotoReplacedListener {

    private final PageSentenceRepository pageSentences;

    private final ReviewDraftRepository drafts;

    PhotoReplacedListener(PageSentenceRepository pageSentences, ReviewDraftRepository drafts) {
        this.pageSentences = pageSentences;
        this.drafts = drafts;
    }

    @EventListener
    void on(PhotoReplaced event) {
        pageSentences.deleteByImage(event.imageId());
        drafts.deleteByImage(event.imageId());
    }
}
