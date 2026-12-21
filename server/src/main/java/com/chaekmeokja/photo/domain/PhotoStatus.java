package com.chaekmeokja.photo.domain;

/**
 * 사진 상태. API와 DB에는 {@link #value()}(소문자)로 나간다. 서버는 {@code registered}·{@code queued}·
 * {@code replaced}만 쓰고 나머지는 워커가 쓴다.
 */
public enum PhotoStatus {
    REGISTERED("registered"),
    QUEUED("queued"),
    PROCESSING("processing"),
    READY("ready"),
    LOW_OCR("low_ocr"),
    FAILED("failed"),
    REPLACED("replaced");

    private final String value;

    PhotoStatus(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }

    /** 모르는 값이면 {@code null} */
    public static PhotoStatus fromValue(String value) {
        for (PhotoStatus status : values()) {
            if (status.value.equals(value)) {
                return status;
            }
        }
        return null;
    }
}
