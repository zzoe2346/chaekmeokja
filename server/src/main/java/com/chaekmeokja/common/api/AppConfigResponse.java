package com.chaekmeokja.common.api;

import com.chaekmeokja.common.config.AppVersionProperties;
import com.chaekmeokja.common.config.BookSearchProperties;
import com.chaekmeokja.common.config.PolicyProperties;
import com.fasterxml.jackson.annotation.JsonInclude;
import org.jspecify.annotations.Nullable;

/**
 * {@code GET /app-config} 응답. 설정 record를 그대로 내보내지 않고 옮겨 담아, 설정 이름을 바꿔도 API가 흔들리지 않게 한다.
 * <p>
 * {@code bookSearchEnabled}: 책 찾기(카카오 키가 있음)가 켜졌는지. 늘 값이 있지만 칸을 더하기 전의 응답을 읽는 앱 테스트가 깨지지 않게
 * 문서에서 필수로 두지 않는다. 꺼져 있으면 앱은 책 추가에서 직접 입력만 보인다.
 */
public record AppConfigResponse(
        String minSupportedVersion,
        String latestVersion,
        @Nullable String updateMessage,
        Agreements agreements,
        Policies policies,
        @JsonInclude(JsonInclude.Include.NON_NULL) @Nullable Boolean bookSearchEnabled) {

    /**
     * 지금 약관·개인정보 처리방침 버전. 앱은 {@code GET /me}의 agreements와 다르면 동의 화면을 다시 띄운다(AUTH-04).
     */
    public record Agreements(String termsVersion, String privacyVersion) {}

    /**
     * {@code blurWarnBelow}(P-CAP-02)는 늘 값이 있지만 문서에서 필수로 두지 않는다. 칸을 더하기 전의 응답을 생성 클라이언트로 읽는
     * 앱 테스트와 캐시가 깨지지 않게 한다. {@code photoClientOcr*}(CAP-08), {@code feelingMemoMaxLength},
     * {@code loadingIndicatorDelayMs}도 같은 이유로 필수로 두지 않는다.
     */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    public record Policies(
            int maxPhotosPerSession,
            @Nullable Double blurWarnBelow,
            int manualTextMaxLength,
            int reviewPollMs,
            @Nullable Integer loadingIndicatorDelayMs,
            int localPhotoCacheDays,
            int localPhotoCacheMB,
            int reviewTimeStepMinutes,
            int deletionReasonMaxLength,
            int bookTitleMaxLength,
            int bookAuthorMaxLength,
            int reviewManualTextsMax,
            int highlightEditMaxLength,
            @Nullable Integer feelingMemoMaxLength,
            @Nullable Long photoClientOcrMaxBytes,
            @Nullable Integer photoClientOcrMaxLines,
            @Nullable Integer photoClientOcrMaxWordsPerLine,
            @Nullable Integer photoClientOcrMaxLineChars) {}

    static AppConfigResponse from(AppVersionProperties app, PolicyProperties p, BookSearchProperties bookSearch) {
        return new AppConfigResponse(
                app.minSupportedVersion(),
                app.latestVersion(),
                app.updateMessage(),
                new Agreements(app.termsVersion(), app.privacyVersion()),
                new Policies(
                        p.maxPhotosPerSession(),
                        p.blurWarnBelow(),
                        p.manualTextMaxLength(),
                        p.reviewPollMs(),
                        p.loadingIndicatorDelayMs(),
                        p.localPhotoCacheDays(),
                        p.localPhotoCacheMb(),
                        p.reviewTimeStepMinutes(),
                        p.deletionReasonMaxLength(),
                        p.bookTitleMaxLength(),
                        p.bookAuthorMaxLength(),
                        p.reviewManualTextsMax(),
                        p.highlightEditMaxLength(),
                        p.feelingMemoMaxLength(),
                        p.photoClientOcrMaxBytes().toBytes(),
                        p.photoClientOcrMaxLines(),
                        p.photoClientOcrMaxWordsPerLine(),
                        p.photoClientOcrMaxLineChars()),
                bookSearch.enabled());
    }
}
