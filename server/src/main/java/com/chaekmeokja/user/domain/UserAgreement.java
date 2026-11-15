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
 * 가입 동의 기록(USER_AGREEMENTS, AUTH-04). 한 번 남기면 바꾸지 않고, 다시 확인하면 새 줄을 쌓는다.
 */
@Entity
@Table(name = "user_agreements")
public class UserAgreement {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, updatable = false)
	private Long userId;

	/** 칼럼 이름은 다음 마이그레이션에서 agreed_at으로 바꾼다 */
	@Column(name = "age_confirmed_at", nullable = false, updatable = false)
	private Instant agreedAt;

	@Column(nullable = false, updatable = false)
	private String termsVersion;

	@Column(nullable = false, updatable = false)
	private String privacyVersion;

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	protected UserAgreement() {
	}

	/** 확인 시각은 서버 시각을 초 단위로 자른 값이다(앱이 보낸 시각을 믿지 않는다) */
	public static UserAgreement record(long userId, String termsVersion, String privacyVersion, Instant now) {
		UserAgreement a = new UserAgreement();
		a.userId = userId;
		a.agreedAt = now.truncatedTo(ChronoUnit.SECONDS);
		a.termsVersion = termsVersion;
		a.privacyVersion = privacyVersion;
		a.createdAt = now;
		return a;
	}

	public Instant agreedAt() {
		return agreedAt;
	}

	public String termsVersion() {
		return termsVersion;
	}

	public String privacyVersion() {
		return privacyVersion;
	}

}
