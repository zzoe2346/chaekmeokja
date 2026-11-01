package com.chaekmeokja.common.error;

import java.util.LinkedHashMap;
import java.util.Map;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.ResponseEntity;
import org.springframework.http.converter.HttpMessageNotReadableException;
import org.springframework.validation.FieldError;
import org.springframework.web.HttpMediaTypeException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.MissingRequestHeaderException;
import org.springframework.web.bind.MissingServletRequestParameterException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.method.annotation.MethodArgumentTypeMismatchException;
import org.springframework.web.servlet.resource.NoResourceFoundException;

/**
 * 모든 에러를 {@code { code, message, details }}로 바꾼다. code는 conventions.md 에러 표에 있는 것만 쓴다.
 * <p>
 * 표에 없는 프레임워크 오류(405 메서드, 415 Content-Type, 파라미터 누락·형식)는 {@code 400 BAD_REQUEST}로 모은다.
 * 표 밖의 code를 만들지 않기 위해서다.
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

	private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

	@ExceptionHandler(BusinessException.class)
	ResponseEntity<ErrorResponse> handleBusiness(BusinessException e) {
		return respond(e.errorCode(), ErrorResponse.of(e.errorCode(), e.getMessage(), e.details()));
	}

	@ExceptionHandler(MethodArgumentNotValidException.class)
	ResponseEntity<ErrorResponse> handleValidation(MethodArgumentNotValidException e) {
		// 앱은 details.fields로 칸 아래에 안내한다(conventions.md VALIDATION_FAILED)
		Map<String, String> fields = new LinkedHashMap<>();
		for (FieldError error : e.getBindingResult().getFieldErrors()) {
			fields.putIfAbsent(error.getField(), error.getDefaultMessage());
		}
		ErrorCode code = ErrorCode.VALIDATION_FAILED;
		return respond(code, ErrorResponse.of(code, code.defaultMessage(), Map.of("fields", fields)));
	}

	@ExceptionHandler(NoResourceFoundException.class)
	ResponseEntity<ErrorResponse> handleNoResource(NoResourceFoundException e) {
		return respond(ErrorCode.NOT_FOUND, ErrorResponse.of(ErrorCode.NOT_FOUND));
	}

	@ExceptionHandler({ HttpMessageNotReadableException.class, HttpRequestMethodNotSupportedException.class,
			HttpMediaTypeException.class, MissingServletRequestParameterException.class,
			MissingRequestHeaderException.class, MethodArgumentTypeMismatchException.class })
	ResponseEntity<ErrorResponse> handleBadRequest(Exception e) {
		log.debug("잘못된 요청: {}", e.getClass().getSimpleName());
		return respond(ErrorCode.BAD_REQUEST, ErrorResponse.of(ErrorCode.BAD_REQUEST));
	}

	@ExceptionHandler(Exception.class)
	ResponseEntity<ErrorResponse> handleUnexpected(Exception e) {
		// 응답에는 원인을 싣지 않는다. X-Request-Id(MDC requestId)로 이 로그를 찾는다
		log.error("처리하지 못한 예외", e);
		return respond(ErrorCode.INTERNAL, ErrorResponse.of(ErrorCode.INTERNAL));
	}

	private static ResponseEntity<ErrorResponse> respond(ErrorCode code, ErrorResponse body) {
		return ResponseEntity.status(code.status()).body(body);
	}

}
