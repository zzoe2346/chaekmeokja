package com.chaekmeokja.session;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Optional;

/**
 * 다른 모듈이 세션을 읽는 공개 인터페이스. library가 서재 홈의 열린 세션과 책 상세의 끝난 세션을 읽는다.
 * 사용자는 내부 ID로 받는다. 부른 쪽의 트랜잭션에 함께 묶이고, 먼저 그 사용자의 만료 세션을 닫으므로(SES-04)
 * 읽기 전용 트랜잭션 안에서 부르지 않는다.
 */
public interface Sessions {

    /**
     * 사진 한 장을 이 세션에 넣을 자리를 잡는다(photo의 사진 등록, CAP-01). 부른 쪽 트랜잭션에서 세션 행을 잠그고({@code FOR UPDATE})
     * 만료 세션을 먼저 닫는다(SES-04). 새 사진이면 {@code photoCount}를 1 늘리고, 다시 찍기({@code replacing})면 세지 않는다.
     * 사진 행을 넣는 쪽이 실패하면 함께 되돌아간다.
     *
     * @return 세션의 내부 ID(사진 행의 {@code session_id})
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 세션이면 404 NOT_FOUND, 되짚어 보기를 마친 세션이면
     * 409 SESSION_CLOSED(CAP-05), 새 사진인데 이미
     * {@code max-photos-per-session}장이면 409 PHOTO_LIMIT_REACHED(P-CAP-04)
     */
    long addPhoto(long userId, String sessionPublicId, boolean replacing);

    /**
     * 온보딩 예시 세션. 부른 쪽 트랜잭션에서 이미 끝난 스캔 세션을 넣는다: {@code scan = true}, {@code reviewing}, 시작·끝 = 지금, 끝난 이유
     * {@code user}, 사진 수 {@code photoCount}. 사진 행은 부른 쪽이 photo로 넣는다. 열려 있지 않아 열린 세션 하나 규칙(P-SES-01)에
     * 걸리지 않고, 스캔 세션이라 기록과 책 상세의 세션 목록에서 빠진다. 책은 부른 쪽이 잠근 그 사용자의 책이어야 한다.
     */
    SessionRef addEndedScan(long userId, long bookId, int photoCount);

    /**
     * 되짚어 보기 조회가 읽는 세션. 만료 세션을 먼저 닫는다(SES-04). 세션 상태는 따지지 않는다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 세션이면 404 NOT_FOUND
     */
    ReviewSession findForReview(long userId, String sessionPublicId);

    /**
     * 되짚어 보기의 임시 저장·완료가 세션 행을 잠근다(R1, ADR 0013). 부른 쪽 트랜잭션에서 만료 세션을 먼저 닫고 세션 행을
     * {@code FOR UPDATE}로 읽는다. 상태 검사는 부른 쪽이 한다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 세션이면 404 NOT_FOUND
     */
    ReviewSession lockForReview(long userId, String sessionPublicId);

    /**
     * 되짚어 보기를 마친다(REV-12): {@code done}, {@code review_completed_at = 지금}. {@link #lockForReview}로 잠근 같은 트랜잭션에서
     * 부른다.
     */
    void completeReview(long sessionId);

    /**
     * 오늘의 독서 요약이 읽는 세션(review). 만료 세션을 먼저 닫는다(SES-04). 세션 상태는 따지지 않는다.
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 세션이면 404 NOT_FOUND
     */
    ReviewedSession reviewed(long userId, String sessionPublicId);

    /** 책 있는 {@code reviewing} 세션을 {@code ended_at} 내림차순으로 최대 {@code limit}개(REV-13). 만료 세션을 먼저 닫는다 */
    List<ReviewingSession> reviewing(long userId, int limit);

    /** 책 있는 {@code reviewing} 세션 수(REV-13 {@code pendingTotal}) */
    long reviewingCount(long userId);

    /**
     * 세션의 책 내부 ID(highlight가 문장의 {@code book_id}를 채운다).
     *
     * @throws com.chaekmeokja.common.error.BusinessException 없으면 404, 책 없는 세션(서랍)이면 409 SESSION_NO_BOOK
     */
    long bookIdOf(long sessionId);

    /** 세션의 공개 ID(se_…). 사진이 가리키는 세션은 사진이 있는 동안 지워지지 않는다(FK) */
    String publicIdOf(long sessionId);

    /** 책 있는 열린 세션. 없거나 시작 후 {@code session-auto-end-after}가 지났으면 빈 값. 책 없는 세션(서랍)은 보지 않는다 */
    Optional<OpenSession> openSession(long userId);

    /** 그 책의 끝난 세션을 {@code started_at} 내림차순으로 최대 {@code limit}개(LIB-04). 열린 세션과 스캔 세션은 넣지 않는다 */
    List<EndedSession> recentEnded(long userId, long bookId, int limit);

    /** 그 책의 끝난 세션 전체 수(LIB-04 {@code sessionTotal}). 스캔 세션은 세지 않는다 */
    long endedCount(long userId, long bookId);

    /** 그 사용자의 세션 공개 ID(se_…)별 내부 ID. 없거나 남의 세션은 빠진다 */
    Map<String, Long> idsOf(long userId, Collection<String> sessionPublicIds);

    /**
     * 서랍: 책 없고 {@code done}이 아닌 세션을 시작 최근 순으로 최대 {@code limit}개. 만료 세션을 먼저 닫는다.
     */
    List<DrawerSession> drawer(long userId, int limit);

    /** 서랍 전체(상한 없이)의 살아 있는 사진 수. 만료 세션을 먼저 닫는다 */
    int drawerPhotoCount(long userId);

    /**
     * 시작 시각이 {@code [from, to)} 안인 끝난 책 있는 세션(열린 세션·서랍·스캔 세션 빼고). 시작 시각 순. 기록 탭의 달별 기록이 쓴다.
     */
    List<ReadSpan> readSpans(long userId, Instant from, Instant to);

    /** 처음 시작한 책 있는 세션(스캔 세션 빼고)의 시각. 세션이 없으면 비어 있다. 기록 탭이 지난달로 갈 수 있는지 볼 때 쓴다 */
    Optional<Instant> firstStartedAt(long userId);
}
