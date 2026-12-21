package com.chaekmeokja.auth.application;

import com.chaekmeokja.auth.domain.RefreshToken;
import com.chaekmeokja.auth.domain.RefreshTokenRepository;
import com.chaekmeokja.auth.domain.RevokeReason;
import com.chaekmeokja.auth.domain.UserTokenLock;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.UserAccount;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 토큰 갱신과 로그아웃({@code POST /auth/refresh}, {@code POST /auth/logout}, AUTH-02).
 * <p>
 * 갱신은 쓴 토큰을 폐기하고 새 토큰을 준다. 폐기된 토큰이 다시 오면 이유를 본다.
 * <ul>
 * <li>갱신에 쓴 토큰(rotated)이 다시 왔다 → 누군가 훔친 토큰을 썼다고 보고 그 계정의 리프레시 토큰을 모두 끊는다.
 * 이미 나간 액세스 토큰은 만료까지 둔다</li>
 * <li>로그아웃한 토큰 → 401만. 다른 기기는 그대로</li>
 * <li>만료된 토큰 → 폐기 이유와 상관없이 401만(만료된 rotated 토큰도 탈취로 치지 않는다)</li>
 * </ul>
 * 같은 토큰이 동시에 오면 하나만 이긴다. 진 요청은 탈취로 치지 않는다. 둘을 가르는 기준은 "요청이 토큰을 처음 읽었을 때 살아
 * 있었는가"다. 동시에 온 요청은 모두 살아 있는 토큰을 읽고 폐기 UPDATE에서 줄을 서므로, 진 쪽은 0행을 받고 401만 받는다.
 * 이미 폐기된 뒤에 도착한 요청은 처음 읽을 때 폐기된 토큰을 보므로 재사용(탈취)이다. 그래서 이긴 요청이 커밋한 뒤 도착한 요청은
 * 몇 ms 차이여도 동시로 보지 않는다.
 * <p>
 * 이 기준은 PostgreSQL READ COMMITTED에 기댄다(문장마다 새 스냅샷, 잠금이 풀린 뒤 조건을 다시 봄). 그래서 격리 수준을 박아 둔다.
 * 같은 사용자의 갱신·전체 폐기·로그아웃은 {@link UserTokenLock}으로 줄을 세운다. 판단은 잠금 전에 처음 읽은 상태로 한다
 * (잠금을 기다린 동시 요청이 이긴 쪽 결과를 보고 탈취로 오인하지 않게).
 */
@Service
public class TokenRefreshService {

    private static final Logger log = LoggerFactory.getLogger(TokenRefreshService.class);

    private final RefreshTokenRepository tokens;

    private final RefreshTokens refreshTokens;

    private final AccessTokens accessTokens;

    private final UserAccounts userAccounts;

    private final UserTokenLock lock;

    private final TransactionTemplate tx;

    private final Clock clock;

    TokenRefreshService(
            RefreshTokenRepository tokens,
            RefreshTokens refreshTokens,
            AccessTokens accessTokens,
            UserAccounts userAccounts,
            UserTokenLock lock,
            PlatformTransactionManager transactionManager,
            Clock clock) {
        this.tokens = tokens;
        this.refreshTokens = refreshTokens;
        this.accessTokens = accessTokens;
        this.userAccounts = userAccounts;
        this.lock = lock;
        this.tx = new TransactionTemplate(transactionManager);
        this.tx.setIsolationLevel(TransactionDefinition.ISOLATION_READ_COMMITTED);
        this.clock = clock;
    }

    /** 갱신 결과(login 응답에서 isNewUser·user를 뺀 모양) */
    public record Refreshed(String accessToken, String refreshToken, long expiresIn) {}

    /**
     * @throws BusinessException 모르는·폐기된·만료된 토큰이면 401 REFRESH_TOKEN_INVALID
     */
    public Refreshed refresh(String rawRefreshToken) {
        // 탈취 감지로 모두 끊은 것은 401을 주더라도 커밋해야 해서, 예외 대신 빈 값으로 트랜잭션을 끝낸 뒤 던진다
        Optional<Refreshed> result = tx.execute(status -> rotate(rawRefreshToken));
        return result.orElseThrow(() -> new BusinessException(ErrorCode.REFRESH_TOKEN_INVALID));
    }

    private Optional<Refreshed> rotate(String raw) {
        Instant now = clock.instant();
        Optional<RefreshToken> found = tokens.findByTokenHash(RefreshToken.hash(raw));
        if (found.isEmpty()) {
            return Optional.empty();
        }
        RefreshToken token = found.get();
        // 만료가 먼저다. 만료된 토큰으로는 어차피 새 토큰을 못 받으니, 예전에 샌 토큰 하나로 사용자를 모든 기기에서
        // 로그아웃시킬 수 없게 탈취 감지에서도 뺀다
        if (token.isExpiredAt(now)) {
            return Optional.empty();
        }
        lock.lock(token.userId());
        if (token.isRevoked()) {
            if (token.revokedReason() == RevokeReason.ROTATED) {
                int revoked = tokens.revokeAllActive(token.userId(), now, RevokeReason.REUSE);
                log.warn("쓴 리프레시 토큰이 다시 와서 계정의 토큰을 모두 끊음: userId={}, 끊은 수={}", token.userId(), revoked);
            }
            return Optional.empty();
        }
        if (tokens.revokeIfActive(token.id(), now, RevokeReason.ROTATED) == 0) {
            // 같은 토큰으로 동시에 온 요청에게 졌다. 탈취가 아니다
            return Optional.empty();
        }
        UserAccount user = userAccounts.get(token.userId());
        return Optional.of(new Refreshed(
                accessTokens.issue(user.publicId()), refreshTokens.issue(user.id()), accessTokens.expiresInSeconds()));
    }

    /**
     * 그 기기의 리프레시 토큰만 끊는다. 내 토큰이 아니거나 이미 끊긴 토큰이면 아무것도 하지 않는다(그래도 204).
     *
     * @param userPublicId 액세스 토큰의 sub
     */
    @Transactional(isolation = Isolation.READ_COMMITTED)
    public void logout(String userPublicId, String rawRefreshToken) {
        userAccounts.findByPublicId(userPublicId).ifPresent(user -> {
            lock.lock(user.id());
            tokens.revokeOwned(RefreshToken.hash(rawRefreshToken), user.id(), clock.instant(), RevokeReason.LOGOUT);
        });
    }
}
