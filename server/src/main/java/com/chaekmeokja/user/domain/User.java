package com.chaekmeokja.user.domain;

import java.time.Instant;
import java.time.LocalTime;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;

/**
 * 계정(USERS). 로그인 공급자는 auth 모듈의 auth_providers에 있고, 여기서는 ID 값으로도 참조하지 않는다.
 */
@Entity
@Table(name = "users")
public class User {

	@Id
	@GeneratedValue(strategy = GenerationType.IDENTITY)
	private Long id;

	@Column(nullable = false, updatable = false)
	private String publicId;

	private String email;

	private boolean notificationAsked;

	private boolean reviewEnabled;

	private LocalTime reviewNotifyAt;

	private String timeZone;

	private boolean hidePreview;

	@Column(nullable = false, updatable = false)
	private Instant createdAt;

	@Column(nullable = false)
	private Instant updatedAt;

	private Instant deletedAt;

	protected User() {
	}

	/** 첫 로그인으로 만드는 계정. 알림은 꺼진 채로 시작한다(D04) */
	public static User register(String publicId, String email, Instant now) {
		User user = new User();
		user.publicId = publicId;
		user.email = email;
		user.reviewEnabled = false;
		user.createdAt = now;
		user.updatedAt = now;
		return user;
	}

	public Long id() {
		return id;
	}

	public String publicId() {
		return publicId;
	}

	/** 가린 이메일. 이메일이 없으면 {@code null} */
	public String emailMasked() {
		return EmailMask.mask(email);
	}

	public boolean notificationAsked() {
		return notificationAsked;
	}

	public boolean reviewEnabled() {
		return reviewEnabled;
	}

	public LocalTime reviewNotifyAt() {
		return reviewNotifyAt;
	}

	public String timeZone() {
		return timeZone;
	}

	public boolean hidePreview() {
		return hidePreview;
	}

}
