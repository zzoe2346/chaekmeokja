package com.chaekmeokja.auth.domain;

import java.time.Instant;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface RefreshTokenRepository extends JpaRepository<RefreshToken, Long> {

    Optional<RefreshToken> findByTokenHash(String tokenHash);

    /**
     * 아직 살아 있을 때만 폐기한다. 같은 토큰을 동시에 폐기하려 하면 DB 행 잠금으로 줄을 서고, 먼저 커밋한 쪽만 1을 받는다.
     * 진 쪽은 잠금이 풀린 뒤 조건을 다시 보고 0을 받는다.
     *
     * @return 폐기한 행 수(0 또는 1)
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(
            "update RefreshToken t set t.revokedAt = :now, t.revokedReason = :reason where t.id = :id and t.revokedAt is null")
    int revokeIfActive(Long id, Instant now, RevokeReason reason);

    /** 이 사용자의 이 토큰이 살아 있으면 폐기한다(로그아웃). 다른 사용자의 토큰이면 아무것도 하지 않는다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("update RefreshToken t set t.revokedAt = :now, t.revokedReason = :reason "
            + "where t.tokenHash = :tokenHash and t.userId = :userId and t.revokedAt is null")
    int revokeOwned(String tokenHash, Long userId, Instant now, RevokeReason reason);

    /** 이 사용자의 살아 있는 토큰을 모두 폐기한다(탈취 감지, 계정 삭제) */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(
            "update RefreshToken t set t.revokedAt = :now, t.revokedReason = :reason where t.userId = :userId and t.revokedAt is null")
    int revokeAllActive(Long userId, Instant now, RevokeReason reason);

    /** 계정 완전 삭제(P-DATA-01) 때 그 계정의 리프레시 토큰을 모두 지운다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM refresh_tokens WHERE user_id = :userId", nativeQuery = true)
    int deleteAllOfUser(long userId);
}
