package com.chaekmeokja.session.domain;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 세션은 없는 세션과 같다(404).
 */
public interface SessionRepository extends JpaRepository<ReadingSession, Long> {

    Optional<ReadingSession> findByPublicIdAndUserId(String publicId, Long userId);

    /** 행을 잠그고 읽는다. 같은 세션을 끝내는 요청이 줄을 선다. 트랜잭션 안에서 부른다 */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select s from ReadingSession s where s.publicId = :publicId and s.userId = :userId")
    Optional<ReadingSession> findOwnedForUpdate(String publicId, Long userId);

    /** 책이 있는 그 상태의 세션. 열린 세션 하나 규칙(P-SES-01)은 책이 있는 세션에만 있다 */
    Optional<ReadingSession> findByUserIdAndStatusAndBookIdIsNotNull(Long userId, SessionStatus status);

    /** 서랍(책 없는 세션) 중 그 상태가 아닌 것({@code DONE}을 넘긴다), 시작 최근 순(인덱스 {@code ix_reading_sessions_user_drawer}) */
    List<ReadingSession> findByUserIdAndBookIdIsNullAndStatusNotOrderByStartedAtDescIdDesc(
            Long userId, SessionStatus status, Limit limit);

    /** 책 상세의 끝난 세션(인덱스 {@code ix_reading_sessions_book_ended}). {@code status}에는 {@code OPEN}을 넘긴다. 스캔 세션은 빠진다 */
    List<ReadingSession> findByUserIdAndBookIdAndStatusNotAndScanFalseOrderByStartedAtDesc(
            Long userId, Long bookId, SessionStatus status, Limit limit);

    /** 서재 홈의 정리할 독서(REV-13), 끝난 시각 최근 순. 책 없는 세션(서랍)은 빠진다 */
    List<ReadingSession> findByUserIdAndStatusAndBookIdIsNotNullOrderByEndedAtDescIdDesc(
            Long userId, SessionStatus status, Limit limit);

    long countByUserIdAndStatusAndBookIdIsNotNull(Long userId, SessionStatus status);

    /**
     * 시작 시각이 {@code [from, to)} 안이고 그 상태가 아닌 책 있는 세션, 시작 시각 순(기록 탭). 책 없는 세션(서랍)과 스캔 세션은
     * 빠진다
     */
    @Query("""
			select s from ReadingSession s
			where s.userId = :userId and s.status <> :status and s.bookId is not null and s.scan = false
			  and s.startedAt >= :from and s.startedAt < :to
			order by s.startedAt asc
			""")
    List<ReadingSession> findReadSpans(Long userId, SessionStatus status, Instant from, Instant to);

    /** 처음 시작한 책 있는 세션(기록 탭). 스캔 세션은 빠진다 */
    Optional<ReadingSession> findFirstByUserIdAndBookIdIsNotNullAndScanFalseOrderByStartedAtAsc(Long userId);

    /** 책 상세의 끝난 세션 수. 스캔 세션은 빠진다 */
    long countByUserIdAndBookIdAndStatusNotAndScanFalse(Long userId, Long bookId, SessionStatus status);

    /** 서랍(책 없고 그 상태가 아닌 세션) 전체의 사진 수. {@code status}에는 {@code DONE}을 넘긴다 */
    @Query("""
			select coalesce(sum(s.photoCount), 0) from ReadingSession s
			where s.userId = :userId and s.bookId is null and s.status <> :status
			""")
    long sumDrawerPhotoCount(Long userId, SessionStatus status);

    /**
     * 그 사용자에게 책 있는 열린 세션이 없을 때만 넣는다(부분 유일 인덱스 {@code ux_reading_sessions_user_open_book}). 넣었으면 1, 이미 있으면 0.
     * 다른 트랜잭션이 넣은 열린 세션이 아직 커밋되지 않았으면 그 결과를 기다리므로, 동시에 와도 한 요청만 1을 받는다.
     */
    @Modifying
    @Query(value = """
			INSERT INTO reading_sessions (public_id, user_id, book_id, scan, status, started_at, created_at, updated_at)
			VALUES (:publicId, :userId, :bookId, :scan, 'open', :now, :now, :now)
			ON CONFLICT (user_id) WHERE status = 'open' AND book_id IS NOT NULL DO NOTHING
			""", nativeQuery = true)
    int insertIfNoneOpen(String publicId, Long userId, Long bookId, boolean scan, Instant now);

    /** 이미 끝난 스캔 세션({@code reviewing})을 넣는다(온보딩 예시). 열린 세션이 아니라 열린 세션 하나 규칙에서 빠진다 */
    @Modifying
    @Query(value = """
			INSERT INTO reading_sessions (public_id, user_id, book_id, scan, status, started_at, ended_at, ended_reason,
			                              photo_count, created_at, updated_at)
			VALUES (:publicId, :userId, :bookId, true, 'reviewing', :now, :now, 'user', :photoCount, :now, :now)
			""", nativeQuery = true)
    int insertEndedScan(String publicId, Long userId, Long bookId, int photoCount, Instant now);

    /** 책 없는 세션(서랍)을 넣는다. 늘 스캔 세션이다. 열린 세션 하나 규칙에서 빠지므로 늘 들어간다 */
    @Modifying
    @Query(value = """
			INSERT INTO reading_sessions (public_id, user_id, book_id, scan, status, started_at, created_at, updated_at)
			VALUES (:publicId, :userId, NULL, true, 'open', :now, :now, :now)
			""", nativeQuery = true)
    int insertWithoutBook(String publicId, Long userId, Instant now);

    /**
     * 그 사용자의 열린 세션 중 {@code cutoff} 이전에 시작한 것을 자동 종료로 닫는다(SES-04, P-SES-02). 사진이 있으면
     * {@code reviewing}, 없으면 {@code done}.
     * {@code ended_at}은 시작 + {@code autoEndSeconds}다. 조건부라 동시에 여러 번 돌아도 결과가 같다(뒤에 온 쪽은 0행).
     * 영속성 컨텍스트를 비워, 뒤에 읽는 엔티티가 닫힌 값을 본다.
     *
     * @return 닫은 세션 수
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
			UPDATE reading_sessions
			SET status = CASE WHEN photo_count > 0 THEN 'reviewing' ELSE 'done' END, ended_at = started_at + :autoEndSeconds * interval '1 second', ended_reason = 'auto',
			    updated_at = :now
			WHERE user_id = :userId AND status = 'open' AND started_at <= :cutoff
			""", nativeQuery = true)
    int closeExpired(Long userId, Instant cutoff, long autoEndSeconds, Instant now);

    /**
     * 그 책의 열린 세션 중 {@code cutoff} 이전에 시작한 것을 자동 종료로 닫는다. {@link #closeExpired}의 책 기준판(책 지우기).
     * 책 삭제 트랜잭션 안에서 부르므로 영속성 컨텍스트를 비우지 않는다(book이 지우려고 잡은 엔티티가 남아야 한다).
     */
    @Modifying(flushAutomatically = true)
    @Query(value = """
			UPDATE reading_sessions
			SET status = CASE WHEN photo_count > 0 THEN 'reviewing' ELSE 'done' END, ended_at = started_at + :autoEndSeconds * interval '1 second', ended_reason = 'auto',
			    updated_at = :now
			WHERE book_id = :bookId AND status = 'open' AND started_at <= :cutoff
			""", nativeQuery = true)
    int closeExpiredOfBook(Long bookId, Instant cutoff, long autoEndSeconds, Instant now);

    boolean existsByBookIdAndStatus(Long bookId, SessionStatus status);

    /** 그 책의 세션 ID 전부(책 지우기에서 {@code SessionsDeleting}에 싣는다) */
    @Query("select s.id from ReadingSession s where s.bookId = :bookId")
    List<Long> findIdsByBookId(Long bookId);

    /** 그 책의 세션을 모두 지운다(책 지우기). 영속성 컨텍스트는 비우지 않는다 */
    @Modifying(flushAutomatically = true)
    @Query("delete from ReadingSession s where s.bookId = :bookId")
    int deleteAllByBook(Long bookId);

    /** 그 사용자의 이 공개 ID들의 세션 */
    List<ReadingSession> findByUserIdAndPublicIdIn(Long userId, Collection<String> publicIds);
}
