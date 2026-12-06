package com.chaekmeokja.common.config;

import java.time.Duration;
import java.time.LocalTime;
import java.time.ZoneId;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.util.unit.DataSize;
import org.springframework.validation.annotation.Validated;

/**
 * 정책 숫자({@code chaekmeokja.policies.*}). 서버 검증과 {@code GET /app-config}가 같은 값을 쓴다.
 * 앱에 내려주는 값은 {@code GET /app-config}의 {@code policies}로 나간다. 토큰 유효 기간처럼 앱에 내려주지 않는 값도 여기 둔다.
 * <p>
 * 하나라도 빠지거나 0 이하면 서버가 뜨지 않는다. 코드에 기본값을 두지 않아 값이 한 곳(application.yml)에만 있게 한다.
 */
@Validated
@ConfigurationProperties("chaekmeokja.policies")
public record PolicyProperties(
		@Positive int maxPhotosPerSession, // P-CAP-04
		@Positive double blurWarnBelow, // P-CAP-02, 앱이 흐림 점수가 이 값 미만이면 다시 찍기를 권한다(CAP-03). 처음 값은 임시
		@Positive int maxActionSuggestions,
		@Positive int maxRegenerations, // P-ACT-02
		@Positive int manualTextMaxLength,
		@Positive int actionContentMaxLength,
		@Positive int actionRestoreSeconds,
		@Positive int reviewPollMs,
		@Positive int loadingIndicatorDelayMs, // SEO-217, 응답이 이 시간(ms) 안에 오지 않을 때만 앱이 로딩 돌림표를 보인다
		@Positive int localPhotoCacheDays,
		@Positive int localPhotoCacheMb,
		@NotNull Duration accessTokenTtl, // P-AUTH-01, 앱에 내려주지 않는다(응답의 expiresIn으로 안다)
		@NotNull Duration refreshTokenTtl, // P-AUTH-01
		@NotNull LocalTime defaultReviewTime, // P-RVW-01, 가입할 때 채우는 알림 시각(사용자 현지 시각)
		@NotNull ZoneId defaultTimeZone, // SET-01, 가입할 때 채우는 시간대
		@Positive int reviewTimeStepMinutes, // SET-01, 알림 시각은 이 분 단위의 배수만 받는다
		@Positive int deletionReasonMaxLength, // SET-05, 계정 삭제 사유 text 최대 글자 수
		@Positive int bookTitleMaxLength, // LIB-03, 한글 한 글자를 1자로
		@Positive int bookAuthorMaxLength, // LIB-03
		@Positive int bookIsbnMaxLength, // 책 찾기에서 고른 책의 ISBN 최대 글자 수. 앱에 내려주지 않는다
		@Positive int bookPublisherMaxLength, // 책 찾기에서 고른 책의 출판사 최대 글자 수. 앱에 내려주지 않는다
		@Positive int bookCoverUrlMaxLength, // 표지 주소 최대 글자 수. 앱에 내려주지 않는다
		@Positive int bookSearchQueryMaxLength, // 책 찾기 검색어 최대 글자 수. 앱에 내려주지 않는다
		@Positive int bookSearchResultLimit, // 책 찾기 결과 최대 수. 앱에 내려주지 않는다
		@Positive int bookSearchPerMinute, // 책 찾기 사용자당 1분 호출 수(서버 한 대 기준). 앱에 내려주지 않는다
		@Positive int pageDefaultLimit, // 목록 limit을 보내지 않았을 때, 앱에 내려주지 않는다
		@Positive int pageMaxLimit, // 목록 limit 최대값, 앱에 내려주지 않는다
		@Positive int libraryReadingBooksLimit, // LIB-01, 서재 홈의 읽는 책 최대 권수
		@NotNull Duration sessionAutoEndAfter, // P-SES-02, 시작 후 이만큼 지나면 세션이 끝난다. 앱에 내려주지 않는다
		@Positive int bookDetailSessionsLimit, // LIB-04, 책 상세의 끝난 세션 최대 개수
		@NotNull DataSize photoMaxBytes, // CAP-01, 넘으면 413 PHOTO_TOO_LARGE. 앱에 내려주지 않는다
		@NotNull Duration photoUploadUrlTtl, // CAP-01, 업로드 주소 유효 시간
		@NotNull DataSize photoClientOcrMaxBytes, // CAP-08, clientOcr를 직렬화한 길이 상한
		@Positive int photoClientOcrMaxLines, // CAP-08, clientOcr 줄 수 상한
		@Positive int photoClientOcrMaxWordsPerLine, // CAP-08, 줄당 단어 수 상한
		@Positive int photoClientOcrMaxLineChars, // CAP-08, 줄 글 글자 수 상한(한글 한 글자를 1자로)
		@NotNull Duration storageDeletionInterval, // 저장소 파일 지우기 예약 작업 주기
		@Positive int storageDeletionBatch, // 저장소 파일 지우기 한 번에 집는 줄 수
		@Positive int reviewRecommendedMax, // P-REV-02, 사진당 추천 문장 수. 앱에 내려주지 않는다
		@Positive int reviewManualTextsMax, // P-REV-04, 사진 한 장의 직접 입력 수
		@NotNull Duration photoViewUrlTtl, // REV-07, 원본 보기 주소 유효 시간. 앱에 내려주지 않는다
		@NotNull Duration idempotencyTtl, // ADR 0010, 멱등성 장부 보관. 앱에 내려주지 않는다
		@Positive int libraryPendingLimit, // REV-13, 서재 홈 pending 최대 줄 수. 앱에 내려주지 않는다
		@NotNull Duration actionLlmTimeout, // ACT-04, 해보기 제안 LLM 제한 시간. 앱에 내려주지 않는다
		@Positive int actionSourceInputMax, // LLM에 주는 문장 수. 앱에 내려주지 않는다
		@Positive int actionLlmCallsMax, // P-ACT-04, 세션당 실제 LLM 호출 상한. 앱에 내려주지 않는다
		@NotNull Duration actionGeneratingStaleAfter, // 오래된 generating을 가져가는 시간. 앱에 내려주지 않는다
		@Positive int highlightSearchMaxLength, // MY-02, 검색어 q 최대 글자 수. 앱에 내려주지 않는다
		@Positive int highlightEditMaxLength, // MY-05, 고친 글 최대 글자 수
		@Positive int feelingMemoMaxLength, // SEO-206·SEO-214, 한 줄 감상 최대 글자 수(한글 한 글자를 1자로)
		@Positive int similarMax, // P-MY-01, 연관 있는 문장 최대 수. 앱에 내려주지 않는다
		@Positive double similarMinScore, // P-MY-01, 이 점수 미만은 뺀다. 앱에 내려주지 않는다
		@Positive int aiCorrectionDailyLimit, // P-MY-03, 사용자당 하루(UTC) AI 교정 횟수. 앱에 내려주지 않는다
		@Positive int aiCorrectionContextSentences, // AI 교정에 주는 앞뒤 맥락 문장 수. 앱에 내려주지 않는다
		@Positive double aiCorrectionMaxChangeRatio, // P-MY-04, 길이 차이 상한 비율. 앱에 내려주지 않는다
		@NotNull Duration aiCorrectionTimeout, // MY-05, AI 교정 LLM 제한 시간. 앱에 내려주지 않는다
		@Positive int libraryRecentHighlightsLimit, // LIB-01, 서재 recentHighlights 수. 앱에 내려주지 않는다
		@NotNull Duration reviewPushLateLimit, // P-RVW-04, 정한 시각에서 이만큼 지나면 그날은 보내지 않는다. 앱에 내려주지 않는다
		@Positive int reviewPushMaxAttempts, // P-RVW-05, 확실히 안 간 실패만 한 행에 모두 이만큼 시도한다. 앱에 내려주지 않는다
		@Positive int reviewPushBodyMaxChars, // P-RVW-06, 푸시 본문 최대 글자 수(넘으면 자르고 …). 앱에 내려주지 않는다
		@NotNull Duration accountPurgeWithin, // P-DATA-01, 지운 계정을 이 안에 완전히 지운다(넘기면 ERROR 로그). 앱에 내려주지 않는다
		@NotNull Duration accountPurgeAfter) { // P-DATA-01, 지운 뒤 이만큼 기다렸다 지운다. 앱에 내려주지 않는다
}
