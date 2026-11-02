package com.chaekmeokja.user.domain;

import java.time.Instant;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * 나이 확인·약관 고지 기록 한 건(USER_AGREEMENTS, AUTH-04). 약관이 바뀌어 다시 확인하면 새 행을 더한다.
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

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	protected UserAgreement() {
	}

	public static UserAgreement confirm(long userId, String termsVersion, String privacyVersion, Instant now) {
		UserAgreement a = new UserAgreement();
		a.userId = userId;
		a.ageConfirmedAt = now;
		a.termsVersion = termsVersion;
		a.privacyVersion = privacyVersion;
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

}
