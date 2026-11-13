package com.chaekmeokja.user.api;

import java.time.Instant;
import java.time.format.DateTimeFormatter;
import java.util.List;

import com.chaekmeokja.user.application.Me;

import org.jspecify.annotations.Nullable;

/**
 * {@code GET /me} 응답. 값이 없는 칸도 키는 내려준다({@code emailMasked}, {@code agreements}가 {@code null}).
 *
 * @param agreements 나이 확인·약관 고지 기록. {@code null}이면 아직 거치지 않았다(AUTH-04)
 */
public record MeResponse(String id, List<String> providers, @Nullable String emailMasked, Settings settings,
		Onboarding onboarding, @Nullable Agreements agreements) {

	private static final DateTimeFormatter REVIEW_TIME = DateTimeFormatter.ofPattern("HH:mm");

	/** @param reviewTime 사용자 현지 시각 {@code "21:00"}. 정하지 않았으면 {@code null} */
	public record Settings(boolean reviewEnabled, @Nullable String reviewTime, @Nullable String timeZone, boolean hidePreview) {
	}

	public record Onboarding(boolean notificationAsked) {
	}

	/**
	 * 가장 최근의 나이 확인·약관 고지 기록. {@code POST /me/agreements}의 응답도 이 모양이다.
	 *
	 * @param aiProcessingVersion AI 처리 안내 버전. 이 칸 전에 남긴 기록이면 {@code null}이고, 앱은 다시 동의 화면을 띄운다(AUTH-05)
	 */
	public record Agreements(Instant ageConfirmedAt, String termsVersion, String privacyVersion,
			@Nullable String aiProcessingVersion) {

		static Agreements from(com.chaekmeokja.user.application.Agreements agreements) {
			return agreements == null ? null
					: new Agreements(agreements.ageConfirmedAt(), agreements.termsVersion(), agreements.privacyVersion(),
							agreements.aiProcessingVersion());
		}

	}

	static MeResponse from(Me me) {
		String reviewTime = me.reviewNotifyAt() == null ? null : me.reviewNotifyAt().format(REVIEW_TIME);
		return new MeResponse(me.id(), me.providers(), me.emailMasked(),
				new Settings(me.reviewEnabled(), reviewTime, me.timeZone(), me.hidePreview()),
				new Onboarding(me.notificationAsked()), Agreements.from(me.agreements()));
	}

}
