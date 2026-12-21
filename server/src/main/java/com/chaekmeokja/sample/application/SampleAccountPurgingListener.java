package com.chaekmeokja.sample.application;

import com.chaekmeokja.sample.domain.SampleBookRepository;
import com.chaekmeokja.user.AccountPurging;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 계정을 완전히 지울 때 그 계정의 예시 책 행을 지운다(P-DATA-01, {@link AccountPurging}). {@code sample_books.user_id}가 사용자 행을
 * 가리키므로 지우지 않으면 사용자 행 삭제가 외래 키에 걸린다. 책·세션·사진은 book이 지운다.
 */
@Component
class SampleAccountPurgingListener {

    private final SampleBookRepository samples;

    SampleAccountPurgingListener(SampleBookRepository samples) {
        this.samples = samples;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        samples.deleteOfUser(event.userId());
    }
}
