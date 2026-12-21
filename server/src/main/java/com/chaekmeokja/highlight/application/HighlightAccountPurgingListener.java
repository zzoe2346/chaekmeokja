package com.chaekmeokja.highlight.application;

import com.chaekmeokja.highlight.domain.HighlightFeelings;
import com.chaekmeokja.highlight.domain.HighlightRepository;
import com.chaekmeokja.user.AccountPurging;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** 계정을 완전히 지울 때 그 계정의 AI 교정 횟수, 감상, 남은 문장을 지운다(P-DATA-01, {@link AccountPurging}) */
@Component
class HighlightAccountPurgingListener {

    private final HighlightRepository highlights;

    private final HighlightFeelings feelings;

    HighlightAccountPurgingListener(HighlightRepository highlights, HighlightFeelings feelings) {
        this.highlights = highlights;
        this.feelings = feelings;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        highlights.deleteCorrectionUsageOfUser(event.userId());
        feelings.deleteAllOfUser(event.userId());
        highlights.deleteAllOfUser(event.userId());
    }
}
