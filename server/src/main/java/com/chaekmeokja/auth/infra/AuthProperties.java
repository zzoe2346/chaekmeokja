package com.chaekmeokja.auth.infra;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 인증 키와 애플 설정({@code chaekmeokja.auth.*}). 서명·암호화 키가 없으면 서버가 뜨지 않는다.
 * 키가 없을 때 임의로 만들어 뜨게 하면 재시작 뒤 저장한 애플 토큰을 풀 수 없어서다.
 * <p>
 * 애플 설정 이름은 인수 테스트(acceptance/support/FakeProviders)와 맞춘 약속이다.
 *
 * @param jwtSecret 액세스 토큰(HS256) 서명 키, base64 32바이트 이상
 * @param tokenEncryptionKey 애플 리프레시 토큰 암호화 키, base64 32바이트
 */
@Validated
@ConfigurationProperties("chaekmeokja.auth")
public record AuthProperties(
        @NotBlank String jwtSecret,
        @NotBlank String tokenEncryptionKey,
        @Valid @NotNull Apple apple) {

    /**
     * 애플 로그인. 식별 값이 비어 있어도 서버는 뜬다(애플 계정 없이 로컬에서 다른 기능을 볼 수 있게). 그때 애플 로그인은 실패한다.
     *
     * @param privateKey 애플 개발자 계정의 .p8 내용(PKCS#8 PEM). client_secret(ES256)을 서명한다
     * @param revokeUri 계정 삭제 때 애플 리프레시 토큰을 해지하는 주소(D01)
     */
    public record Apple(
            String clientId,
            String teamId,
            String keyId,
            String privateKey,
            @NotBlank String jwksUri,
            @NotBlank String tokenUri,
            @NotBlank String revokeUri) {}
}
