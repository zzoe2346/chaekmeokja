package com.chaekmeokja.common.id;

/**
 * 공개 ID의 종류 접두어. API 문서의 예시(us_4kd9..., bk_8f3k...)와 같다. 새 종류는 그 기능 작업 때 더한다.
 */
public enum IdPrefix {
    USER("us"),
    BOOK("bk"),
    SESSION("se"),
    PHOTO("ph"),
    HIGHLIGHT("hl"),
    /** 오늘의 복습 한 행(reminder의 reviews). 되짚어 보기와 다르다 */
    DAILY_REVIEW("rv");

    private final String value;

    IdPrefix(String value) {
        this.value = value;
    }

    public String value() {
        return value;
    }
}
