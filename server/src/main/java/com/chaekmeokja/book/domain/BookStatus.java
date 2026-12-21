package com.chaekmeokja.book.domain;

/**
 * 책 상태. API와 DB에는 {@link #value()}(소문자)로 나간다.
 */
public enum BookStatus {
    READING("reading"),
    FINISHED("finished");

    private final String value;

    BookStatus(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }

    /** 모르는 값이면 {@code null} */
    public static BookStatus fromValue(String value) {
        for (BookStatus status : values()) {
            if (status.value.equals(value)) {
                return status;
            }
        }
        return null;
    }
}
