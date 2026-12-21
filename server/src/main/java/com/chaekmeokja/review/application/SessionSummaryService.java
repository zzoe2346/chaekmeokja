package com.chaekmeokja.review.application;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.highlight.Highlights;
import com.chaekmeokja.session.ReviewedSession;
import com.chaekmeokja.session.Sessions;
import com.chaekmeokja.user.UserAccounts;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 오늘의 독서 요약(ACT-05·06). 세션·문장·알림 물음 여부를 모은다. 표가 없다.
 */
@Service
public class SessionSummaryService {

    private static final String OPEN = "open";

    private final Sessions sessions;

    private final Highlights highlights;

    private final UserAccounts userAccounts;

    SessionSummaryService(Sessions sessions, Highlights highlights, UserAccounts userAccounts) {
        this.sessions = sessions;
        this.highlights = highlights;
        this.userAccounts = userAccounts;
    }

    /**
     * 끝난 세션의 요약. 사진 없이 끝난 세션과 {@code reviewing} 세션도 답한다. 만료된 열린 세션을 닫으므로 쓰기 트랜잭션이다.
     *
     * @throws BusinessException 없거나 남의 세션이면 404 NOT_FOUND, 열린 세션이면 409 INVALID_STATE
     */
    @Transactional
    public SessionSummary summary(String userPublicId, String sessionPublicId) {
        long userId = userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED))
                .id();
        ReviewedSession session = sessions.reviewed(userId, sessionPublicId);
        if (OPEN.equals(session.status())) {
            throw new BusinessException(ErrorCode.INVALID_STATE);
        }
        int savedCount = highlights.confirmedOf(session.id()).size();
        boolean ask = savedCount > 0
                && highlights
                        .firstConfirmedSessionId(userId)
                        .map(id -> id == session.id())
                        .orElse(false)
                && !userAccounts.notificationAsked(userId);
        return new SessionSummary(session.readSeconds(), session.photoCount(), savedCount, ask, session.scan());
    }
}
