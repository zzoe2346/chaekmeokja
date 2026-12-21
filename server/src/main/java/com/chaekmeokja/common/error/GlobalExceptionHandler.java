package com.chaekmeokja.common.error;

import java.util.LinkedHashMap;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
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
 * 모든 에러를 {@code { code, message, details }}로 바꾼다. code는 {@link ErrorCode}에 있는 것만 쓴다.
 * <p>
 * 표에 없는 프레임워크 오류(405 메서드, 415 Content-Type, 파라미터 누락·형식·검증)는 {@code 400 BAD_REQUEST}로 모은다.
 * 표 밖의 code를 만들지 않기 위해서다. 위에서 따로 받지 않은 Spring MVC 예외는 {@link org.springframework.web.ErrorResponse}로
 * 상태를 보고 4xx면 BAD_REQUEST(404는 NOT_FOUND), 5xx면 INTERNAL로 바꾼다.
 * DispatcherServlet 밖에서 난 오류(/error로 가는 것)는 {@link ApiErrorController}가 같은 모양으로 만든다.
 */
@RestControllerAdvice
public class GlobalExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(GlobalExceptionHandler.class);

    @ExceptionHandler(BusinessException.class)
    ResponseEntity<ErrorResponse> handleBusiness(BusinessException e) {
        ResponseEntity<ErrorResponse> response =
                respond(e.errorCode(), ErrorResponse.of(e.errorCode(), e.getMessage(), e.details()));
        if (e instanceof RateLimitedException limited) {
            return ResponseEntity.status(response.getStatusCode())
                    .header(HttpHeaders.RETRY_AFTER, Long.toString(limited.retryAfterSeconds()))
                    .body(response.getBody());
        }
        return response;
    }

    @ExceptionHandler(MethodArgumentNotValidException.class)
    ResponseEntity<ErrorResponse> handleValidation(MethodArgumentNotValidException e) {
        // 앱은 details.fields로 칸 아래에 안내한다(ErrorCode.VALIDATION_FAILED)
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

    @ExceptionHandler({
        HttpMessageNotReadableException.class,
        HttpRequestMethodNotSupportedException.class,
        HttpMediaTypeException.class,
        MissingServletRequestParameterException.class,
        MissingRequestHeaderException.class,
        MethodArgumentTypeMismatchException.class
    })
    ResponseEntity<ErrorResponse> handleBadRequest(Exception e) {
        log.debug("잘못된 요청: {}", e.getClass().getSimpleName());
        return respond(ErrorCode.BAD_REQUEST, ErrorResponse.of(ErrorCode.BAD_REQUEST));
    }

    /** 표에 맞는 code가 없는 HTTP 상태를 표 안의 code로 모은다. ApiErrorController도 쓴다. */
    static ErrorCode fromStatus(int status) {
        if (status == 404) {
            return ErrorCode.NOT_FOUND;
        }
        if (status >= 400 && status < 500) {
            return ErrorCode.BAD_REQUEST;
        }
        return ErrorCode.INTERNAL;
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<ErrorResponse> handleUnexpected(Exception e) {
        // 위에서 받지 않은 Spring MVC 예외(파라미터 제약 위반, ResponseStatusException 등)는 자기 HTTP 상태를 안다
        ErrorCode code = e instanceof org.springframework.web.ErrorResponse spring
                ? fromStatus(spring.getStatusCode().value())
                : ErrorCode.INTERNAL;
        if (code == ErrorCode.INTERNAL) {
            // 응답에는 원인을 싣지 않는다. X-Request-Id(MDC requestId)로 이 로그를 찾는다
            log.error("처리하지 못한 예외", e);
        }
        return respond(code, ErrorResponse.of(code));
    }

    private static ResponseEntity<ErrorResponse> respond(ErrorCode code, ErrorResponse body) {
        return ResponseEntity.status(code.status()).body(body);
    }
}
