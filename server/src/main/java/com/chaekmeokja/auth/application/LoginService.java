package com.chaekmeokja.auth.application;

import com.chaekmeokja.auth.domain.AuthProvider;
import com.chaekmeokja.auth.domain.AuthProviderRepository;
import com.chaekmeokja.auth.domain.UserTokenLock;
import com.chaekmeokja.auth.infra.TokenCipher;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.UserAccount;
import com.chaekmeokja.user.UserAccounts;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 소셜 로그인과 첫 가입({@code POST /auth/{provider}/login}, AUTH-01).
 * <p>
 * 순서: ① 공급자 검증(외부 HTTP, 트랜잭션 밖) → ② 한 트랜잭션에서 계정 찾기·만들기와 리프레시 토큰 발급.
 * 검증이나 애플 코드 교환이 실패하면 ②에 가지 않으므로 계정이 생기지 않는다.
 * <p>
 * 같은 사람의 첫 로그인이 동시에 오면 둘 다 "계정 없음"을 보고 만들려 한다. auth_providers의
 * {@code (provider, provider_user_id)} 유일 키가 하나만 통과시키고, 진 쪽은 저장이 실패해 만든 계정까지 함께 되돌린다.
 * 진 쪽은 새 트랜잭션에서 한 번 더 찾으므로 이긴 쪽 계정으로 로그인한다. 그래서 모두 200, 계정은 하나,
 * {@code isNewUser} true는 한 번이다.
 * <p>
 * 이미 있는 계정이면 리프레시 토큰을 내기 전에 {@link UserTokenLock}을 잡아 계정 삭제와 줄을 선다(SET-05). 잠그지 않으면
 * 삭제의 "모두 폐기"가 지나간 뒤 이 로그인의 토큰이 들어가 지운 계정에 살아 있는 토큰이 남는다. 잠금을 기다리는 사이 계정이
 * 지워졌으면 새 트랜잭션에서 한 번 더 찾는다. 공급자 연결도 지워졌으므로 새 계정으로 가입한다(D02).
 */
@Service
public class LoginService {

    private final Map<String, ProviderTokenVerifier> verifiers;

    private final AuthProviderRepository providers;

    private final UserAccounts userAccounts;

    private final RefreshTokens refreshTokens;

    private final AccessTokens accessTokens;

    private final TokenCipher cipher;

    private final UserTokenLock lock;

    private final TransactionTemplate tx;

    private final Clock clock;

    LoginService(
            List<ProviderTokenVerifier> verifiers,
            AuthProviderRepository providers,
            UserAccounts userAccounts,
            RefreshTokens refreshTokens,
            AccessTokens accessTokens,
            TokenCipher cipher,
            UserTokenLock lock,
            TransactionTemplate tx,
            Clock clock) {
        this.verifiers =
                verifiers.stream().collect(Collectors.toMap(ProviderTokenVerifier::provider, Function.identity()));
        this.providers = providers;
        this.userAccounts = userAccounts;
        this.refreshTokens = refreshTokens;
        this.accessTokens = accessTokens;
        this.cipher = cipher;
        this.lock = lock;
        this.tx = tx;
        this.clock = clock;
    }

    /**
     * @param provider 경로의 공급자. 검증기가 없는 공급자(이 단계는 애플 말고 모두)는 404 NOT_FOUND
     */
    public LoginResult login(String provider, ProviderCredentials credentials) {
        ProviderTokenVerifier verifier = verifiers.get(provider);
        if (verifier == null) {
            throw new BusinessException(ErrorCode.NOT_FOUND);
        }
        VerifiedIdentity identity = verifier.verify(credentials);
        String encryptedAppleToken =
                identity.appleRefreshToken() == null ? null : cipher.encrypt(identity.appleRefreshToken());
        try {
            return tx.execute(status -> signIn(identity, encryptedAppleToken));
        } catch (DataIntegrityViolationException | AccountDeletedMeanwhile lostRace) {
            return tx.execute(status -> signIn(identity, encryptedAppleToken));
        }
    }

    /**
     * 손님으로 시작한다({@code POST /auth/guest}). 공급자 없이 새 계정을 만들고 토큰을 낸다. 한 트랜잭션이라 토큰 저장이 실패하면 계정도
     * 남지 않는다. 손님인지는 연결된 공급자가 없는 것으로 앱이 가린다({@code GET /me}의 providers).
     */
    public LoginResult guest() {
        return tx.execute(status -> {
            UserAccount user = userAccounts.register(null);
            String refreshToken = refreshTokens.issue(user.id());
            return new LoginResult(
                    accessTokens.issue(user.publicId()),
                    refreshToken,
                    accessTokens.expiresInSeconds(),
                    true,
                    user,
                    List.of());
        });
    }

    /**
     * 손님 계정에 공급자를 붙인다({@code POST /auth/{provider}/link}). 손님이 처음 실제로 찍기 전에 부른다.
     * <ul>
     * <li>그 공급자 계정이 아직 어느 계정에도 없으면: 지금 손님 계정에 붙인다. 손님이 모은 데이터가 그대로 남는다. 같은 사용자 ID로 새 토큰</li>
     * <li>이미 다른 계정에 있으면: 그 계정으로 로그인한 것과 같다(다른 사용자 ID). 손님 계정은 그대로 두고, 앱이 지운다({@code DELETE /me})</li>
     * <li>부른 계정이 손님이 아니면(이미 공급자가 있으면): 로그인과 같다. 두 번째 공급자를 붙이지 않는다</li>
     * </ul>
     * 손님 계정을 잠가 같은 손님의 두 요청이 둘 다 붙이지 않게 한다. 공급자 유일 키에 지면 한 번 더 찾는다(로그인과 같음).
     */
    public LoginResult link(String userPublicId, String provider, ProviderCredentials credentials) {
        ProviderTokenVerifier verifier = verifiers.get(provider);
        if (verifier == null) {
            throw new BusinessException(ErrorCode.NOT_FOUND);
        }
        VerifiedIdentity identity = verifier.verify(credentials);
        String encryptedAppleToken =
                identity.appleRefreshToken() == null ? null : cipher.encrypt(identity.appleRefreshToken());
        try {
            return tx.execute(status -> linkOrSignIn(userPublicId, identity, encryptedAppleToken));
        } catch (DataIntegrityViolationException | AccountDeletedMeanwhile lostRace) {
            return tx.execute(status -> linkOrSignIn(userPublicId, identity, encryptedAppleToken));
        }
    }

    private LoginResult linkOrSignIn(String userPublicId, VerifiedIdentity identity, String encryptedAppleToken) {
        UserAccount caller = userAccounts
                .findByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        lock.lock(caller.id());
        boolean guest = providers.findByUserIdOrderByIdAsc(caller.id()).isEmpty();
        boolean taken = providers
                .findByProviderAndProviderUserId(identity.provider(), identity.providerUserId())
                .isPresent();
        if (!guest || taken) {
            return signIn(identity, encryptedAppleToken);
        }
        providers.saveAndFlush(AuthProvider.link(
                caller.id(), identity.provider(), identity.providerUserId(), encryptedAppleToken, clock.instant()));
        UserAccount user = userAccounts.attachEmail(caller.id(), identity.email());
        String refreshToken = refreshTokens.issue(user.id());
        return new LoginResult(
                accessTokens.issue(user.publicId()),
                refreshToken,
                accessTokens.expiresInSeconds(),
                false,
                user,
                List.of(identity.provider()));
    }

    /** 로그인이 잠금을 기다리는 사이 그 계정이 지워졌다. 트랜잭션을 되돌리고 한 번 더 찾는다 */
    private static final class AccountDeletedMeanwhile extends RuntimeException {

        AccountDeletedMeanwhile() {
            super(null, null, false, false);
        }
    }

    private LoginResult signIn(VerifiedIdentity identity, String encryptedAppleToken) {
        var linked = providers.findByProviderAndProviderUserId(identity.provider(), identity.providerUserId());
        boolean newUser = linked.isEmpty();
        UserAccount user;
        if (newUser) {
            user = userAccounts.register(identity.email());
            // 바로 flush해 유일 키 위반을 여기서 드러낸다(커밋 때가 아니라). 그래야 위의 재시도가 받는다
            providers.saveAndFlush(AuthProvider.link(
                    user.id(), identity.provider(), identity.providerUserId(), encryptedAppleToken, clock.instant()));
        } else {
            lock.lock(linked.get().userId());
            user = userAccounts.find(linked.get().userId()).orElseThrow(AccountDeletedMeanwhile::new);
            linked.get().replaceAppleRefreshToken(encryptedAppleToken, clock.instant());
        }
        String refreshToken = refreshTokens.issue(user.id());
        List<String> linkedProviders = providers.findByUserIdOrderByIdAsc(user.id()).stream()
                .map(AuthProvider::provider)
                .toList();
        return new LoginResult(
                accessTokens.issue(user.publicId()),
                refreshToken,
                accessTokens.expiresInSeconds(),
                newUser,
                user,
                linkedProviders);
    }
}
