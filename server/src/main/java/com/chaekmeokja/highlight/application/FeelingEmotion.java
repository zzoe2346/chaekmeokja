package com.chaekmeokja.highlight.application;

import com.fasterxml.jackson.annotation.JsonValue;
import java.util.Arrays;
import java.util.Optional;

/**
 * 감상에서 고를 수 있는 감정 8개. API에는 소문자 키로 나간다. 화면 문구(위로 등)는 앱 카탈로그에 둔다.
 * <p>
 * 키를 더하면 이미 나간 앱이 모르는 값을 받으니, 앱이 모르는 키를 무시하는지 먼저 본다.
 */
public enum FeelingEmotion {

    /** 위로 */
    COMFORT("comfort"),
    /** 깨달음 */
    INSIGHT("insight"),
    /** 공감 */
    EMPATHY("empathy"),
    /** 설렘 */
    EXCITEMENT("excitement"),
    /** 감탄 */
    AWE("awe"),
    /** 반성 */
    REFLECTION("reflection"),
    /** 의문 */
    QUESTION("question"),
    /** 결심 */
    RESOLVE("resolve");

    private final String key;

    FeelingEmotion(String key) {
        this.key = key;
    }

    /** API와 DB에 쓰는 키 */
    @JsonValue
    public String key() {
        return key;
    }

    /** 키에 맞는 감정. 목록 밖이면 빈 값 */
    static Optional<FeelingEmotion> of(String key) {
        return Arrays.stream(values()).filter(e -> e.key.equals(key)).findFirst();
    }
}
