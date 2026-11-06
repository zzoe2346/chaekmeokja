package com.chaekmeokja.reminder.infra.apns;

import java.time.Duration;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * APNs 연결 값({@code chaekmeokja.push.apns.*}, spec "설정", ADR 0026). 키는 환경 변수 {@code APNS_*}로 넣고 커밋하지 않는다.
 *
 * @param teamId 애플 팀 ID(JWT {@code iss})
 * @param keyId .p8 키 ID(JWT 헤더 {@code kid})
 * @param privateKey .p8 파일 내용(PKCS#8 PEM). 환경 변수에서는 줄바꿈을 {@code \n}으로 적어도 된다
 * @param topic 앱 번들 ID({@code apns-topic})
 * @param baseUrl APNs 주소. 테스트는 가짜 서버로 바꾼다
 * @param timeout 요청 하나의 제한 시간
 * @param tokenRefresh 인증 토큰을 다시 만드는 주기. 애플은 20분보다 자주 바꾸는 것과 1시간 넘은 토큰을 거절한다
 */
@Validated
@ConfigurationProperties("chaekmeokja.push.apns")
public record ApnsProperties(String teamId, String keyId, String privateKey, String topic, @NotBlank String baseUrl,
		@NotNull Duration timeout, @NotNull Duration tokenRefresh) {

	/** 키가 로그에 찍히지 않게 가린다 */
	@Override
	public String toString() {
		return "ApnsProperties[topic=" + topic + ", baseUrl=" + baseUrl + "]";
	}

}
