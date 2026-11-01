package com.chaekmeokja.common.error;

import org.springframework.http.HttpStatus;

/**
 * API 에러 코드. docs/dev/api/conventions.md "에러 코드" 표와 1:1이다(ErrorCodeDocTest가 확인한다).
 * <p>
 * 앱은 {@code code}로 분기하고 {@code message}는 그대로 화면에 띄운다. 표에 message 칸이 없어 기본 문구는 여기서 정했다.
 */
public enum ErrorCode {

	BAD_REQUEST(HttpStatus.BAD_REQUEST, "요청을 처리하지 못했어요"),
	UNAUTHORIZED(HttpStatus.UNAUTHORIZED, "다시 로그인해 주세요"),
	REFRESH_TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "로그인이 만료됐어요. 다시 로그인해 주세요"),
	PROVIDER_TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "로그인하지 못했어요. 다시 시도해 주세요"),
	FORBIDDEN(HttpStatus.FORBIDDEN, "볼 수 없는 내용이에요"),
	NOT_FOUND(HttpStatus.NOT_FOUND, "찾을 수 없어요"),
	ACCOUNT_EXISTS(HttpStatus.CONFLICT, "같은 이메일로 가입한 계정이 있어요"),
	BOOK_DUPLICATE(HttpStatus.CONFLICT, "이미 서재에 있는 책이에요"),
	BOOK_HAS_OPEN_SESSION(HttpStatus.CONFLICT, "읽고 있는 책이에요. 독서를 먼저 끝내 주세요"),
	SESSION_ALREADY_OPEN(HttpStatus.CONFLICT, "이미 읽고 있는 책이 있어요"),
	SESSION_CLOSED(HttpStatus.CONFLICT, "이미 정리를 마친 독서예요. 새로 시작해 주세요"),
	PHOTO_LIMIT_REACHED(HttpStatus.CONFLICT, "이번 독서에서 찍을 수 있는 사진을 다 찍었어요"),
	UPLOAD_NOT_FOUND(HttpStatus.CONFLICT, "사진이 올라가지 않았어요. 다시 올려 주세요"),
	REVIEW_NOT_READY(HttpStatus.CONFLICT, "아직 사진을 읽고 있어요"),
	NO_HIGHLIGHTS(HttpStatus.CONFLICT, "남긴 문장이 없어요"),
	REGENERATE_LIMIT(HttpStatus.CONFLICT, "다시 제안받기를 모두 썼어요"),
	INVALID_STATE(HttpStatus.CONFLICT, "지금은 할 수 없어요. 새로고침해 주세요"),
	IDEMPOTENCY_IN_PROGRESS(HttpStatus.CONFLICT, "요청을 처리하고 있어요. 잠시 뒤 다시 시도해 주세요"),
	SUGGESTION_IN_PROGRESS(HttpStatus.CONFLICT, "해볼 것을 고르고 있어요. 잠시만 기다려 주세요"),
	RESTORE_EXPIRED(HttpStatus.GONE, "되돌릴 수 있는 시간이 지났어요"),
	PHOTO_TOO_LARGE(HttpStatus.CONTENT_TOO_LARGE, "사진이 너무 커요"),
	INVALID_SELECTION(HttpStatus.UNPROCESSABLE_CONTENT, "고른 문장을 다시 확인해 주세요"),
	VALIDATION_FAILED(HttpStatus.UNPROCESSABLE_CONTENT, "입력한 내용을 확인해 주세요"),
	IDEMPOTENCY_KEY_REUSED(HttpStatus.UNPROCESSABLE_CONTENT, "요청을 처리하지 못했어요"),
	RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS, "요청이 많아요. 잠시 뒤 다시 시도해 주세요"),
	ACTION_UNAVAILABLE(HttpStatus.SERVICE_UNAVAILABLE, "지금은 해볼 것을 고르지 못했어요"),
	AI_CORRECTION_UNAVAILABLE(HttpStatus.SERVICE_UNAVAILABLE, "지금은 고치지 못했어요"),
	/** 표에 없는 서버 오류. 응답 헤더의 X-Request-Id로 로그를 찾는다 */
	INTERNAL(HttpStatus.INTERNAL_SERVER_ERROR, "잠시 문제가 생겼어요. 다시 시도해 주세요");

	private final HttpStatus status;
	private final String defaultMessage;

	ErrorCode(HttpStatus status, String defaultMessage) {
		this.status = status;
		this.defaultMessage = defaultMessage;
	}

	public HttpStatus status() {
		return status;
	}

	public String defaultMessage() {
		return defaultMessage;
	}

}
