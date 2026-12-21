package com.chaekmeokja.session.application;

import com.chaekmeokja.book.BookDeleted;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.session.SessionsDeleting;
import com.chaekmeokja.session.domain.SessionRepository;
import com.chaekmeokja.session.domain.SessionStatus;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 책을 지울 때 그 책의 세션을 지운다(LIB-05). book이 책 행을 잠근 뒤 같은 트랜잭션에서 낸
 * {@link BookDeleted}를 동기로 받는다. 시작도 같은 책 행을 잠그므로 시작과 삭제가 동시에 와도 하나가 먼저 끝난다.
 */
@Component
class BookDeletedListener {

    private final SessionRepository sessions;

    private final PolicyProperties policies;

    private final Clock clock;

    private final ApplicationEventPublisher events;

    BookDeletedListener(
            SessionRepository sessions, PolicyProperties policies, Clock clock, ApplicationEventPublisher events) {
        this.sessions = sessions;
        this.policies = policies;
        this.clock = clock;
        this.events = events;
    }

    /**
     * 만료 세션을 먼저 닫고(SES-04), 그래도 열린 세션이 있으면 409 BOOK_HAS_OPEN_SESSION을 던져 책 삭제를 되돌린다.
     * 없으면 {@link SessionsDeleting}을 낸 뒤 그 책의 세션을 모두 지운다.
     */
    @EventListener
    @Transactional
    public void on(BookDeleted event) {
        Instant now = clock.instant();
        Duration after = policies.sessionAutoEndAfter();
        sessions.closeExpiredOfBook(event.bookId(), now.minus(after), after.toSeconds(), now);
        if (sessions.existsByBookIdAndStatus(event.bookId(), SessionStatus.OPEN)) {
            throw new BusinessException(ErrorCode.BOOK_HAS_OPEN_SESSION);
        }
        List<Long> sessionIds = sessions.findIdsByBookId(event.bookId());
        if (!sessionIds.isEmpty()) {
            // 세션의 데이터를 가진 모듈(photo)이 같은 트랜잭션에서 먼저 지운다
            events.publishEvent(new SessionsDeleting(sessionIds));
        }
        sessions.deleteAllByBook(event.bookId());
    }
}
