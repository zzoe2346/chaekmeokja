package com.chaekmeokja.user.domain;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 지운 계정({@code deleted_at}이 찍힌 계정)을 빼고 찾는다(SET-05).
 */
public interface UserRepository extends JpaRepository<User, Long> {

    @Query("select u from User u where u.publicId = :publicId and u.deletedAt is null")
    Optional<User> findActiveByPublicId(String publicId);

    @Query("select u from User u where u.id = :id and u.deletedAt is null")
    Optional<User> findActiveById(Long id);

    /** 살아 있는 계정을 내부 ID 순으로, {@code afterId} 뒤부터(복습 예약 작업) */
    @Query("select u from User u where u.id > :afterId and u.deletedAt is null order by u.id")
    List<User> findActiveAfter(long afterId, Limit limit);

    @Query("select count(u) > 0 from User u where u.publicId = :publicId and u.deletedAt is null")
    boolean existsActiveByPublicId(String publicId);

    /**
     * 행을 잠그고({@code SELECT … FOR UPDATE}) 읽는다. 같은 계정을 고치는 요청(설정 변경, 계정 삭제)이 줄을 서서, 서로 다른 칸을
     * 바꾼 동시 요청이 서로의 쓰기를 덮지 않는다(엔티티는 모든 칸을 한꺼번에 UPDATE한다). 트랜잭션 안에서 부른다.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select u from User u where u.publicId = :publicId and u.deletedAt is null")
    Optional<User> findActiveByPublicIdForUpdate(String publicId);

    /**
     * 완전히 지울 차례가 된 계정(계정 완전 삭제, P-DATA-01): {@code deleted_at}이 {@code cutoff} 이전인 계정의 내부 ID를 지운 순으로.
     * {@code skip}은 이번 실행에서 지우지 못해 앞줄에 남은 계정 수다(지운 계정은 표에서 사라진다)
     */
    @Query(value = """
			SELECT id FROM users WHERE deleted_at IS NOT NULL AND deleted_at <= :cutoff
			ORDER BY deleted_at, id LIMIT :limit OFFSET :skip
			""", nativeQuery = true)
    List<Long> findPurgeableIds(Instant cutoff, int limit, int skip);

    /**
     * 지운 계정의 행을 잠근다({@code FOR UPDATE SKIP LOCKED}). 다른 트랜잭션(다른 서버의 같은 작업)이 잡고 있거나 이미 지워졌으면 빈 값.
     * 트랜잭션 안에서 부른다
     */
    @Query(
            value = "SELECT id FROM users WHERE id = :id AND deleted_at IS NOT NULL FOR UPDATE SKIP LOCKED",
            nativeQuery = true)
    Optional<Long> lockDeletedSkipLocked(long id);

    /** {@code deleted_at}이 {@code cutoff} 이전인데 아직 남은 계정 수(기한을 넘긴 계정) */
    @Query(
            value = "SELECT count(*) FROM users WHERE deleted_at IS NOT NULL AND deleted_at <= :cutoff",
            nativeQuery = true)
    long countDeletedBefore(Instant cutoff);

    /** 지운 계정의 사용자 행을 지운다. 그 계정을 가리키는 행이 남아 있으면 외래 키에 걸려 실패한다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM users WHERE id = :id AND deleted_at IS NOT NULL", nativeQuery = true)
    int deletePurged(long id);
}
