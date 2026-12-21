package com.chaekmeokja.common.config;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * 책 찾기의 카카오 책 검색 연결 값({@code chaekmeokja.book-search.*}). book이 부르고, {@code GET /app-config}가 켜졌는지 알린다.
 * 키가 비면 서버는 뜨고 책 찾기는 503 BOOK_SEARCH_UNAVAILABLE이다.
 *
 * @param apiKey 카카오 REST API 키({@code KAKAO_REST_API_KEY}). 빈 값이면 부르지 않는다
 * @param baseUrl 카카오 API 주소. 테스트는 가짜 서버로 바꾼다
 * @param timeout 연결·응답 제한 시간
 */
@Validated
@ConfigurationProperties("chaekmeokja.book-search")
public record BookSearchProperties(
        String apiKey, @NotBlank String baseUrl, @NotNull Duration timeout) {

    /** 키가 있으면 켜짐 */
    public boolean enabled() {
        return apiKey != null && !apiKey.isBlank();
    }

    /** API 키가 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "BookSearchProperties[baseUrl=" + baseUrl + ", timeout=" + timeout + ", enabled=" + enabled() + "]";
    }
}
