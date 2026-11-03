package com.chaekmeokja.auth.application;

import java.time.Clock;
import java.util.List;
import java.util.Objects;

import com.chaekmeokja.auth.domain.AuthProvider;
import com.chaekmeokja.auth.domain.AuthProviderRepository;
import com.chaekmeokja.auth.domain.RefreshTokenRepository;
import com.chaekmeokja.auth.domain.RevokeReason;
import com.chaekmeokja.auth.domain.UserTokenLock;
import com.chaekmeokja.user.DisconnectedProviders;
import com.chaekmeokja.user.LinkedProviders;

import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * user 모듈의 {@link LinkedProviders}를 auth_providers·refresh_tokens로 구현한다({@code GET /me}의 providers, 계정 삭제).
 */
@Component
class AuthLinkedProviders implements LinkedProviders {

	private final AuthProviderRepository providers;

	private final RefreshTokenRepository tokens;

	private final UserTokenLock lock;

	private final Clock clock;

	AuthLinkedProviders(AuthProviderRepository providers, RefreshTokenRepository tokens, UserTokenLock lock,
			Clock clock) {
		this.providers = providers;
		this.tokens = tokens;
		this.lock = lock;
		this.clock = clock;
	}

	@Override
	@Transactional(readOnly = true)
	public List<String> of(long userId) {
		return providers.findByUserIdOrderByIdAsc(userId).stream().map(AuthProvider::provider).toList();
	}

	/**
	 * 같은 계정의 토큰 갱신과 {@link UserTokenLock}으로 줄을 선다. 잠그지 않으면, 아직 커밋하지 않은 갱신이 만든 새 리프레시 토큰을
	 * "모두 폐기"가 보지 못하고 지나가 그 토큰이 살아남는다({@link TokenRefreshService}의 탈취 감지와 같은 경합).
	 * 잠금을 잡은 뒤의 폐기 문장은 그사이 커밋된 토큰까지 본다(READ COMMITTED, 부르는 쪽이 정한다).
	 * 잠금을 기다리던 갱신은 처음 읽은 토큰이 이미 폐기돼 401을 받는다.
	 */
	@Override
	@Transactional
	public DisconnectedProviders disconnect(long userId) {
		lock.lock(userId);
		tokens.revokeAllActive(userId, clock.instant(), RevokeReason.ACCOUNT_DELETED);
		List<AuthProvider> linked = providers.findByUserIdOrderByIdAsc(userId);
		List<String> appleTokens = linked.stream().map(AuthProvider::appleRefreshToken).filter(Objects::nonNull).toList();
		providers.deleteAllInBatch(linked);
		return new DisconnectedProviders(appleTokens);
	}

}
