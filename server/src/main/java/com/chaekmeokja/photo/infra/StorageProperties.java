package com.chaekmeokja.photo.infra;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import java.net.URI;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 사진 저장소(S3 호환, ADR 0018) 연결 값({@code chaekmeokja.storage.*}). 로컬은 docker compose의 SeaweedFS, 값은 {@code .env}의 {@code S3_*}.
 *
 * @param endpoint 저장소 주소. 업로드 주소도 이 주소로 서명하므로 앱이 닿을 수 있는 주소여야 한다
 */
@Validated
@ConfigurationProperties("chaekmeokja.storage")
public record StorageProperties(
        @NotNull URI endpoint,
        @NotBlank String region,
        @NotBlank String bucket,
        @NotBlank String accessKey,
        @NotBlank String secretKey) {

    /** 비밀 키가 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "StorageProperties[endpoint=" + endpoint + ", region=" + region + ", bucket=" + bucket + "]";
    }
}
