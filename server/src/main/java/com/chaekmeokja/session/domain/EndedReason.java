package com.chaekmeokja.session.domain;

/**
 * 세션이 끝난 까닭. API와 DB에는 {@link #value()}(소문자)로 나간다.
 */
public enum EndedReason {

    /** 사용자가 독서 끝을 눌렀다(SES-03) */
    USER("user"),
    /** 시작 후 정해진 시간이 지나 저절로 끝났다(SES-04, P-SES-02) */
    AUTO("auto");

    private final String value;

    EndedReason(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }

    /** 모르는 값이면 {@code null} */
    public static EndedReason fromValue(String value) {
        for (EndedReason reason : values()) {
            if (reason.value.equals(value)) {
                return reason;
            }
        }
        return null;
    }
}
