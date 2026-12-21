package com.chaekmeokja.auth.infra.dev;

import com.chaekmeokja.auth.application.ProviderCredentials;
import com.chaekmeokja.auth.application.ProviderTokenVerifier;
import com.chaekmeokja.auth.application.VerifiedIdentity;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.util.regex.Pattern;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/**
 * 개발용 로그인({@code POST /auth/dev/login}). 애플 개발자 계정 없이 실제 기기에서 앱을 돌려 보려고 둔다.
 * {@code token}에 적은 이름이 곧 그 계정이다. 같은 이름이면 같은 계정으로 들어간다.
 * <p>
 * {@code chaekmeokja.auth.dev-login.enabled=true}일 때만 빈이 생긴다. 기본은 꺼짐이고, 꺼져 있으면 검증기가 없어
 * 다른 없는 공급자처럼 404 NOT_FOUND다. 운영 환경 변수에는 켜지 않는다.
 */
@Component
@ConditionalOnProperty(name = "chaekmeokja.auth.dev-login.enabled", havingValue = "true")
class DevTokenVerifier implements ProviderTokenVerifier {

    private static final Logger log = LoggerFactory.getLogger(DevTokenVerifier.class);

    /** 영문 소문자, 숫자, -만, 1~40자. 이름이 로그나 화면에 그대로 보여도 괜찮은 값만 받는다 */
    private static final Pattern NAME = Pattern.compile("[a-z0-9-]{1,40}");

    DevTokenVerifier() {
        log.warn("개발용 로그인이 켜져 있다(chaekmeokja.auth.dev-login.enabled). 운영에서는 끌 것");
    }

    @Override
    public String provider() {
        return "dev";
    }

    @Override
    public VerifiedIdentity verify(ProviderCredentials credentials) {
        if (credentials.token() == null || !NAME.matcher(credentials.token()).matches()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED);
        }
        return new VerifiedIdentity("dev", credentials.token(), null, null);
    }
}
