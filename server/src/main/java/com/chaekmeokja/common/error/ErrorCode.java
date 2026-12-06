package com.chaekmeokja.common.error;

import org.springframework.http.HttpStatus;

/**
 * API 에러 코드. 에러 응답은 HTTP 상태 + {@code { code, message, details }}이다.
 * <p>
 * 앱은 {@code code}로 분기하고 {@code message}는 그대로 화면에 띄운다. 상수마다 언제 쓰는지와 앱이 할 일을 적는다.
 */
public enum ErrorCode {

	/** 형식이 틀린 요청. 앱: 개발 중 버그. 사용자에게는 일반 오류 문구 */
	BAD_REQUEST(HttpStatus.BAD_REQUEST, "요청을 처리하지 못했어요"),
	/** 액세스 토큰 없음·만료. 앱: {@code /auth/refresh} 후 한 번 재시도 */
	UNAUTHORIZED(HttpStatus.UNAUTHORIZED, "다시 로그인해 주세요"),
	/** 리프레시 토큰 만료·폐기. 앱: 로그인 화면 */
	REFRESH_TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "로그인이 만료됐어요. 다시 로그인해 주세요"),
	/** 소셜 토큰 검증 실패. 앱: 다시 로그인 */
	PROVIDER_TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "로그인하지 못했어요. 다시 시도해 주세요"),
	/** 권한이 없는 요청. 다른 사용자의 리소스에는 쓰지 않는다({@link #NOT_FOUND}). 앱: 있어서는 안 됨. 로그 */
	FORBIDDEN(HttpStatus.FORBIDDEN, "볼 수 없는 내용이에요"),
	/** 없거나 지운 리소스, 다른 사용자의 리소스(있는지 알리지 않는다). 앱: 목록으로 돌아감 */
	NOT_FOUND(HttpStatus.NOT_FOUND, "찾을 수 없어요"),
	/** 같은 이메일, 다른 공급자. 앱: 계정 연결 안내(AUTH-03) */
	ACCOUNT_EXISTS(HttpStatus.CONFLICT, "같은 이메일로 가입한 계정이 있어요"),
	/** 같은 책이 이미 있음. 앱: 그 책으로 이동(LIB-03) */
	BOOK_DUPLICATE(HttpStatus.CONFLICT, "이미 서재에 있는 책이에요"),
	/** 읽는 중인 책 삭제. 앱: 세션을 끝내라고 안내 */
	BOOK_HAS_OPEN_SESSION(HttpStatus.CONFLICT, "읽고 있는 책이에요. 독서를 먼저 끝내 주세요"),
	/** 세션이 이미 열려 있음. 앱: 열린 세션의 독서 중 화면으로 이동(P-SES-01) */
	SESSION_ALREADY_OPEN(HttpStatus.CONFLICT, "이미 읽고 있는 책이 있어요"),
	/** 되짚어 보기를 마친 세션에 사진 추가. 앱: 새 세션 시작 안내 */
	SESSION_CLOSED(HttpStatus.CONFLICT, "이미 정리를 마친 독서예요. 새로 시작해 주세요"),
	/** 세션당 사진 한도 초과. 앱: 세션 끝내기 안내(P-CAP-04) */
	PHOTO_LIMIT_REACHED(HttpStatus.CONFLICT, "이번 독서에서 찍을 수 있는 사진을 다 찍었어요"),
	/** 파일이 저장소에 없음. 앱: 업로드부터 다시 */
	UPLOAD_NOT_FOUND(HttpStatus.CONFLICT, "사진이 올라가지 않았어요. 다시 올려 주세요"),
	/** 분석 중인 사진이 남음. 앱: 진행 표시를 보여 주고 기다림 */
	REVIEW_NOT_READY(HttpStatus.CONFLICT, "아직 사진을 읽고 있어요"),
	/** 남긴 문장 없이 해보기 요청. 앱: 완료 요약으로 */
	NO_HIGHLIGHTS(HttpStatus.CONFLICT, "남긴 문장이 없어요"),
	/** 다시 제안 한도 초과. 앱: 버튼 비활성(P-ACT-02) */
	REGENERATE_LIMIT(HttpStatus.CONFLICT, "다시 제안을 다 썼어요"),
	/** 허용되지 않는 상태 전이. 앱: 리소스를 다시 불러옴 */
	INVALID_STATE(HttpStatus.CONFLICT, "지금은 할 수 없어요. 새로고침해 주세요"),
	/** 같은 {@code Idempotency-Key} 요청을 아직 처리 중. 앱: 잠시 뒤 같은 키로 다시 보냄(ADR 0010) */
	IDEMPOTENCY_IN_PROGRESS(HttpStatus.CONFLICT, "요청을 처리하고 있어요. 잠시 뒤 다시 시도해 주세요"),
	/** 이 세션의 해보기 제안을 만드는 중. 앱: 잠시 뒤 다시 불러 만들어진 제안을 받음(ADR 0014) */
	SUGGESTION_IN_PROGRESS(HttpStatus.CONFLICT, "해볼 것을 고르고 있어요"),
	/** 삭제 복구 시간이 지남. 앱: 실행 취소 숨김 */
	RESTORE_EXPIRED(HttpStatus.GONE, "되돌릴 수 있는 시간이 지났어요"),
	/** 사진 크기 한도 초과. 앱: 다시 압축해 올림 */
	PHOTO_TOO_LARGE(HttpStatus.CONTENT_TOO_LARGE, "사진이 너무 커요"),
	/** 문장 범위가 틀림·겹침. 앱: 되짚어 보기를 다시 불러옴 */
	INVALID_SELECTION(HttpStatus.UNPROCESSABLE_CONTENT, "고른 문장을 다시 확인해 주세요"),
	/** 길이·필수값 위반. 앱: {@code details.fields}로 칸 아래 안내 */
	VALIDATION_FAILED(HttpStatus.UNPROCESSABLE_CONTENT, "입력한 내용을 확인해 주세요"),
	/** 같은 {@code Idempotency-Key}에 다른 요청 본문. 앱: 개발 중 버그. 새 키로 보냄(ADR 0010) */
	IDEMPOTENCY_KEY_REUSED(HttpStatus.UNPROCESSABLE_CONTENT, "요청을 처리하지 못했어요"),
	/** 요청 제한. 앱: {@code Retry-After} 후 재시도 */
	RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS, "요청이 많아요. 잠시 뒤 다시 시도해 주세요"),
	/** LLM 실패·시간 초과. 앱: 완료 요약으로 넘김(ACT-04) */
	ACTION_UNAVAILABLE(HttpStatus.SERVICE_UNAVAILABLE, "지금은 해볼 것을 고르지 못했어요"),
	/** AI 교정 LLM 실패·시간 초과. 앱: "지금은 고치지 못했어요", 직접 고치기는 그대로 가능(MY-05) */
	AI_CORRECTION_UNAVAILABLE(HttpStatus.SERVICE_UNAVAILABLE, "지금은 고치지 못했어요"),
	/** 책 찾기(카카오)를 못 씀: 키 없음, 카카오 오류·시간 초과. 앱: 직접 입력 칸을 보인다 */
	BOOK_SEARCH_UNAVAILABLE(HttpStatus.SERVICE_UNAVAILABLE, "지금은 책을 찾지 못했어요"),
	/** 위에 없는 서버 오류. 앱: 응답 헤더의 {@code X-Request-Id}로 로그를 찾는다 */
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
