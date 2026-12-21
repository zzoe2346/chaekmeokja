package com.chaekmeokja.reminder.infra.apns;

import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * APNs 연결 값({@code chaekmeokja.push.apns.*}, ADR 0026). 키는 환경 변수 {@code APNS_*}로 넣고 커밋하지 않는다.
 *
 * @param teamId 애플 팀 ID(JWT {@code iss})
 * @param keyId .p8 키 ID(JWT 헤더 {@code kid})
 * @param privateKey .p8 파일 내용(PKCS#8 PEM). 환경 변수에서는 줄바꿈을 {@code \n}으로 적어도 된다
 * @param topic 앱 번들 ID({@code apns-topic})
 * @param environment {@code production}이면 운영 APNs, 그 밖은 sandbox({@code APNS_ENVIRONMENT})
 * @param baseUrl APNs 주소. 비우면 {@code environment}로 정한다. 테스트는 가짜 서버로 바꾼다
 * @param timeout 요청 하나의 제한 시간
 * @param tokenRefresh 인증 토큰을 다시 만드는 주기. 애플은 20분보다 자주 바꾸는 것과 1시간 넘은 토큰을 거절한다
 */
@Validated
@ConfigurationProperties("chaekmeokja.push.apns")
public record ApnsProperties(
        String teamId,
        String keyId,
        String privateKey,
        String topic,
        String environment,
        String baseUrl,
        @NotNull Duration timeout,
        @NotNull Duration tokenRefresh) {

    static final String PRODUCTION_URL = "https://api.push.apple.com";

    static final String SANDBOX_URL = "https://api.sandbox.push.apple.com";

    /** 보낼 주소. 설정한 주소가 있으면 그것, 없으면 {@code environment}가 {@code production}일 때만 운영 주소 */
    @Override
    public String baseUrl() {
        if (baseUrl != null && !baseUrl.isBlank()) {
            return baseUrl;
        }
        return "production".equals(environment) ? PRODUCTION_URL : SANDBOX_URL;
    }

    /** 서명 키 셋이나 topic 중 하나라도 비면 실제로 보내지 않는다({@link LoggingPushSender}) */
    boolean hasKeys() {
        return !isBlank(teamId) && !isBlank(keyId) && !isBlank(privateKey) && !isBlank(topic);
    }

    private static boolean isBlank(String value) {
        return value == null || value.isBlank();
    }

    /** 키가 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "ApnsProperties[topic=" + topic + ", environment=" + environment + ", baseUrl=" + baseUrl() + "]";
    }
}
