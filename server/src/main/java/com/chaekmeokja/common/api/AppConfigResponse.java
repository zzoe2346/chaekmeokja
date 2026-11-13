package com.chaekmeokja.common.api;

import com.chaekmeokja.common.config.AppVersionProperties;
import com.chaekmeokja.common.config.PolicyProperties;

import com.fasterxml.jackson.annotation.JsonInclude;

import org.jspecify.annotations.Nullable;

/**
 * {@code GET /app-config} 응답. 설정 record를 그대로 내보내지 않고 옮겨 담아, 설정 이름을 바꿔도 API가 흔들리지 않게 한다.
 */
public record AppConfigResponse(String minSupportedVersion, String latestVersion, @Nullable String updateMessage,
		Agreements agreements, Policies policies) {

	/**
	 * 지금 약관·개인정보 처리방침·AI 처리 안내 버전. 앱은 {@code GET /me}의 agreements와 다르면 확인 화면을 다시 띄운다(AUTH-04,
	 * AUTH-05). {@code aiProcessingVersion}은 늘 값이 있지만 문서에서 필수로 두지 않는다. 칸을 더하기 전의 응답을 생성 클라이언트로
	 * 읽는 앱 테스트가 깨지지 않게 한다({@code Policies}와 같은 이유, docs/work/2026-11-13-user-ai-consent report.md).
	 */
	@JsonInclude(JsonInclude.Include.NON_NULL)
	public record Agreements(String termsVersion, String privacyVersion, @Nullable String aiProcessingVersion) {
	}

	/**
	 * {@code blurWarnBelow}(P-CAP-02)는 늘 값이 있지만 문서에서 필수로 두지 않는다. 칸을 더하기 전의 응답을 생성 클라이언트로 읽는
	 * 앱 테스트와 캐시가 깨지지 않게 한다(docs/work/2026-11-09-ios-reading-session report.md). {@code photoClientOcr*}(CAP-08)도
	 * 같은 이유로 필수로 두지 않는다.
	 */
	@JsonInclude(JsonInclude.Include.NON_NULL)
	public record Policies(int maxPhotosPerSession, @Nullable Double blurWarnBelow, int maxActionSuggestions,
			int maxRegenerations, int manualTextMaxLength, int actionContentMaxLength, int actionRestoreSeconds,
			int reviewPollMs, int localPhotoCacheDays, int localPhotoCacheMB, int reviewTimeStepMinutes,
			int deletionReasonMaxLength, int bookTitleMaxLength, int bookAuthorMaxLength, int reviewManualTextsMax,
			int highlightEditMaxLength, @Nullable Long photoClientOcrMaxBytes, @Nullable Integer photoClientOcrMaxLines,
			@Nullable Integer photoClientOcrMaxWordsPerLine, @Nullable Integer photoClientOcrMaxLineChars) {
	}

	static AppConfigResponse from(AppVersionProperties app, PolicyProperties p) {
		return new AppConfigResponse(app.minSupportedVersion(), app.latestVersion(), app.updateMessage(),
				new Agreements(app.termsVersion(), app.privacyVersion(), app.aiProcessingVersion()), new Policies(p.maxPhotosPerSession(), p.blurWarnBelow(), p.maxActionSuggestions(),
						p.maxRegenerations(), p.manualTextMaxLength(), p.actionContentMaxLength(),
						p.actionRestoreSeconds(), p.reviewPollMs(), p.localPhotoCacheDays(), p.localPhotoCacheMb(),
						p.reviewTimeStepMinutes(), p.deletionReasonMaxLength(), p.bookTitleMaxLength(),
						p.bookAuthorMaxLength(), p.reviewManualTextsMax(), p.highlightEditMaxLength(),
						p.photoClientOcrMaxBytes().toBytes(), p.photoClientOcrMaxLines(),
						p.photoClientOcrMaxWordsPerLine(), p.photoClientOcrMaxLineChars()));
	}

}
