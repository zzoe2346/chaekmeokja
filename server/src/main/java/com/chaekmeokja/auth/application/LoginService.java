package com.chaekmeokja.auth.application;

import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.function.Function;
import java.util.stream.Collectors;

import com.chaekmeokja.auth.domain.AuthProvider;
import com.chaekmeokja.auth.domain.AuthProviderRepository;
import com.chaekmeokja.auth.infra.TokenCipher;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.UserAccount;
import com.chaekmeokja.user.UserAccounts;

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
 */
@Service
public class LoginService {

	private final Map<String, ProviderTokenVerifier> verifiers;

	private final AuthProviderRepository providers;

	private final UserAccounts userAccounts;

	private final RefreshTokens refreshTokens;

	private final AccessTokens accessTokens;

	private final TokenCipher cipher;

	private final TransactionTemplate tx;

	private final Clock clock;

	LoginService(List<ProviderTokenVerifier> verifiers, AuthProviderRepository providers, UserAccounts userAccounts,
			RefreshTokens refreshTokens, AccessTokens accessTokens, TokenCipher cipher, TransactionTemplate tx,
			Clock clock) {
		this.verifiers = verifiers.stream().collect(Collectors.toMap(ProviderTokenVerifier::provider, Function.identity()));
		this.providers = providers;
		this.userAccounts = userAccounts;
		this.refreshTokens = refreshTokens;
		this.accessTokens = accessTokens;
		this.cipher = cipher;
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
		String encryptedAppleToken = identity.appleRefreshToken() == null ? null
				: cipher.encrypt(identity.appleRefreshToken());
		try {
			return tx.execute(status -> signIn(identity, encryptedAppleToken));
		}
		catch (DataIntegrityViolationException lostFirstLoginRace) {
			return tx.execute(status -> signIn(identity, encryptedAppleToken));
		}
	}

	private LoginResult signIn(VerifiedIdentity identity, String encryptedAppleToken) {
		var linked = providers.findByProviderAndProviderUserId(identity.provider(), identity.providerUserId());
		boolean newUser = linked.isEmpty();
		UserAccount user;
		if (newUser) {
			user = userAccounts.register(identity.email());
			// 바로 flush해 유일 키 위반을 여기서 드러낸다(커밋 때가 아니라). 그래야 위의 재시도가 받는다
			providers.saveAndFlush(AuthProvider.link(user.id(), identity.provider(), identity.providerUserId(),
					encryptedAppleToken, clock.instant()));
		}
		else {
			linked.get().replaceAppleRefreshToken(encryptedAppleToken, clock.instant());
			user = userAccounts.get(linked.get().userId());
		}
		String refreshToken = refreshTokens.issue(user.id());
		List<String> linkedProviders = providers.findByUserIdOrderByIdAsc(user.id()).stream()
			.map(AuthProvider::provider)
			.toList();
		return new LoginResult(accessTokens.issue(user.publicId()), refreshToken, accessTokens.expiresInSeconds(),
				newUser, user, linkedProviders);
	}

}
