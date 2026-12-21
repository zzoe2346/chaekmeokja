package com.chaekmeokja.session.domain;

/**
 * 세션 상태. API와 DB에는 {@link #value()}(소문자)로 나간다.
 */
public enum SessionStatus {
    OPEN("open"),
    /** 사진이 있는 세션이 끝났다. 되짚어 보기로 간다(SES-03·04, CAP-05) */
    REVIEWING("reviewing"),
    DONE("done");

    private final String value;

    SessionStatus(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }

    /** 모르는 값이면 {@code null} */
    public static SessionStatus fromValue(String value) {
        for (SessionStatus status : values()) {
            if (status.value.equals(value)) {
                return status;
            }
        }
        return null;
    }
}
