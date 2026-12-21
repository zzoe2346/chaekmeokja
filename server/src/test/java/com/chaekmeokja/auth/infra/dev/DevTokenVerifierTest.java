package com.chaekmeokja.auth.infra.dev;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.chaekmeokja.auth.application.ProviderCredentials;
import com.chaekmeokja.auth.application.VerifiedIdentity;
import com.chaekmeokja.common.error.BusinessException;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * 개발용 로그인 검증기. 켠 서버를 따로 띄우면 컨텍스트가 하나 더 생겨 전체 테스트의 DB 연결이 모자라서, 검증기만 확인한다.
 * 꺼진 기본값(404)은 {@code DevLoginOffTest}, 계정 찾기·만들기는 AUTH-01 인수 테스트가 본다.
 */
class DevTokenVerifierTest {

    private final DevTokenVerifier verifier = new DevTokenVerifier();

    @Test
    @DisplayName("이름이 곧 계정 → provider dev, providerUserId는 이름, 이메일과 애플 토큰 없음")
    void nameIsTheAccount() {
        VerifiedIdentity identity = verifier.verify(new ProviderCredentials("tester-1", null, null));

        assertThat(verifier.provider()).isEqualTo("dev");
        assertThat(identity).isEqualTo(new VerifiedIdentity("dev", "tester-1", null, null));
    }

    @Test
    @DisplayName("이름 규칙(영문 소문자, 숫자, -, 1~40자)을 어기면 → VALIDATION_FAILED")
    void badNameRejected() {
        for (String bad : new String[] {"Tester!", "a".repeat(41), "", "이름"}) {
            assertThatThrownBy(() -> verifier.verify(new ProviderCredentials(bad, null, null)))
                    .isInstanceOf(BusinessException.class)
                    .hasFieldOrPropertyWithValue("errorCode", com.chaekmeokja.common.error.ErrorCode.VALIDATION_FAILED);
        }
    }
}
