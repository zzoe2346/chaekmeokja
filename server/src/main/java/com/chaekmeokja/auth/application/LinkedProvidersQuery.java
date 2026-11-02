package com.chaekmeokja.auth.application;

import java.util.List;

import com.chaekmeokja.auth.domain.AuthProvider;
import com.chaekmeokja.auth.domain.AuthProviderRepository;
import com.chaekmeokja.user.LinkedProviders;

import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** user 모듈의 {@link LinkedProviders}를 auth_providers로 구현한다({@code GET /me}의 providers) */
@Component
class LinkedProvidersQuery implements LinkedProviders {

	private final AuthProviderRepository providers;

	LinkedProvidersQuery(AuthProviderRepository providers) {
		this.providers = providers;
	}

	@Override
	@Transactional(readOnly = true)
	public List<String> of(long userId) {
		return providers.findByUserIdOrderByIdAsc(userId).stream().map(AuthProvider::provider).toList();
	}

}
