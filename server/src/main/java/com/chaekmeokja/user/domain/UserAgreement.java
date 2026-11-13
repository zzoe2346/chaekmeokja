package com.chaekmeokja.user.domain;

import java.time.Instant;
import java.time.temporal.ChronoUnit;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * 나이 확인·약관 고지·AI 처리 동의 기록(USER_AGREEMENTS, AUTH-04, AUTH-05). 한 번 남기면 바꾸지 않고, 다시 확인하면 새 줄을 쌓는다.
 */
@Entity
@Table(name = "user_agreements")
public class UserAgreement {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, updatable = false)
	private Long userId;

	@Column(nullable = false, updatable = false)
	private Instant ageConfirmedAt;

	@Column(nullable = false, updatable = false)
	private String termsVersion;

	@Column(nullable = false, updatable = false)
	private String privacyVersion;

	/** AI 처리 안내 버전(AUTH-05). V13 전에 남긴 행은 비어 있다 */
	@Column(updatable = false)
	private String aiProcessingVersion;

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	protected UserAgreement() {
	}

	/** 확인 시각은 서버 시각을 초 단위로 자른 값이다(앱이 보낸 시각을 믿지 않는다) */
	public static UserAgreement record(long userId, String termsVersion, String privacyVersion,
			String aiProcessingVersion, Instant now) {
		UserAgreement a = new UserAgreement();
		a.userId = userId;
		a.ageConfirmedAt = now.truncatedTo(ChronoUnit.SECONDS);
		a.termsVersion = termsVersion;
		a.privacyVersion = privacyVersion;
		a.aiProcessingVersion = aiProcessingVersion;
		a.createdAt = now;
		return a;
	}

	public Instant ageConfirmedAt() {
		return ageConfirmedAt;
	}

	public String termsVersion() {
		return termsVersion;
	}

	public String privacyVersion() {
		return privacyVersion;
	}

	/** V13 전에 남긴 행이면 {@code null} */
	public String aiProcessingVersion() {
		return aiProcessingVersion;
	}

}
