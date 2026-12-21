package com.chaekmeokja.auth.application;

import com.chaekmeokja.auth.domain.AuthProviderRepository;
import com.chaekmeokja.auth.domain.RefreshTokenRepository;
import com.chaekmeokja.user.AccountPurging;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * 계정을 완전히 지울 때 그 계정의 리프레시 토큰(요청 때 폐기만 했다)과 남은 공급자 연결을 지운다(P-DATA-01, {@link AccountPurging})
 */
@Component
class AuthAccountPurgingListener {

    private final RefreshTokenRepository tokens;

    private final AuthProviderRepository providers;

    AuthAccountPurgingListener(RefreshTokenRepository tokens, AuthProviderRepository providers) {
        this.tokens = tokens;
        this.providers = providers;
    }

    @EventListener
    @Transactional
    public void on(AccountPurging event) {
        tokens.deleteAllOfUser(event.userId());
        providers.deleteAllOfUser(event.userId());
    }
}
