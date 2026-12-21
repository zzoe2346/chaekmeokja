package com.chaekmeokja.common.error;

import java.util.Map;

/**
 * 에러 응답 본문. {@code details}는 더할 것이 없으면 빈 객체다(앱이 늘 같은 모양으로 읽게).
 */
public record ErrorResponse(String code, String message, Map<String, Object> details) {

    public static ErrorResponse of(ErrorCode errorCode) {
        return new ErrorResponse(errorCode.name(), errorCode.defaultMessage(), Map.of());
    }

    public static ErrorResponse of(ErrorCode errorCode, String message, Map<String, Object> details) {
        return new ErrorResponse(errorCode.name(), message, details);
    }
}
