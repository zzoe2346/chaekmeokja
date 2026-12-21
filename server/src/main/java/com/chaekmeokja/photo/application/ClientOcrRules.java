package com.chaekmeokja.photo.application;

import com.chaekmeokja.common.config.PolicyProperties;
import tools.jackson.databind.JsonNode;

/**
 * 사진 등록 {@code clientOcr} version 1의 모양 검사(CAP-08).
 * <p>
 * 모양과 범위만 본다. 단어 글을 이은 것이 줄 글과 같은지, 이미지 크기가 사진과 같은지는 워커가 본다. 모르는 칸은 받는다.
 */
final class ClientOcrRules {

    static final int VERSION = 1;

    private static final int ENGINE_MAX_LENGTH = 40;

    private static final int IMAGE_MAX_PIXELS = 10000;

    /** 상자 합(x + w, y + h)이 1을 넘어도 받는 부동소수 오차 */
    private static final double BOX_TOLERANCE = 0.001;

    private final PolicyProperties policies;

    ClientOcrRules(PolicyProperties policies) {
        this.policies = policies;
    }

    /** @return 모든 규칙을 지키면 true. 객체가 아니어도 false */
    boolean accepts(JsonNode ocr) {
        if (!ocr.isObject() || !isIntIn(ocr.get("version"), VERSION, VERSION)) {
            return false;
        }
        JsonNode engine = ocr.get("engine");
        if (engine == null || !engine.isString() || !lengthIn(engine.asString(), 1, ENGINE_MAX_LENGTH)) {
            return false;
        }
        if (!isIntIn(ocr.get("imageWidth"), 1, IMAGE_MAX_PIXELS)
                || !isIntIn(ocr.get("imageHeight"), 1, IMAGE_MAX_PIXELS)) {
            return false;
        }
        JsonNode lines = ocr.get("lines");
        if (lines == null || !lines.isArray() || lines.size() > policies.photoClientOcrMaxLines()) {
            return false;
        }
        for (JsonNode line : lines) {
            if (!acceptsLine(line)) {
                return false;
            }
        }
        return true;
    }

    private boolean acceptsLine(JsonNode line) {
        if (!line.isObject()) {
            return false;
        }
        JsonNode text = line.get("text");
        if (text == null
                || !text.isString()
                || text.asString().codePoints().allMatch(ClientOcrRules::isSpace)
                || !lengthIn(text.asString(), 1, policies.photoClientOcrMaxLineChars())) {
            return false;
        }
        JsonNode confidence = line.get("confidence");
        if (confidence == null || !confidence.isNumber() || confidence.asDouble() < 0 || confidence.asDouble() > 1) {
            return false;
        }
        if (!acceptsBox(line.get("box"))) {
            return false;
        }
        JsonNode words = line.get("words");
        if (words == null
                || !words.isArray()
                || words.isEmpty()
                || words.size() > policies.photoClientOcrMaxWordsPerLine()) {
            return false;
        }
        for (JsonNode word : words) {
            if (!acceptsWord(word)) {
                return false;
            }
        }
        return true;
    }

    private static boolean acceptsWord(JsonNode word) {
        if (!word.isObject()) {
            return false;
        }
        JsonNode text = word.get("text");
        if (text == null
                || !text.isString()
                || text.asString().isEmpty()
                || text.asString().codePoints().anyMatch(ClientOcrRules::isSpace)) {
            return false;
        }
        return acceptsBox(word.get("box"));
    }

    private static boolean acceptsBox(JsonNode box) {
        if (box == null || !box.isObject()) {
            return false;
        }
        JsonNode x = box.get("x");
        JsonNode y = box.get("y");
        JsonNode w = box.get("w");
        JsonNode h = box.get("h");
        if (!isUnit(x) || !isUnit(y) || !isUnit(w) || !isUnit(h)) {
            return false;
        }
        return w.asDouble() > 0
                && h.asDouble() > 0
                && x.asDouble() + w.asDouble() <= 1 + BOX_TOLERANCE
                && y.asDouble() + h.asDouble() <= 1 + BOX_TOLERANCE;
    }

    /** 공백 글자. NBSP 같은 유니코드 공백도 친다 */
    private static boolean isSpace(int codePoint) {
        return Character.isWhitespace(codePoint) || Character.isSpaceChar(codePoint);
    }

    /** 0~1 숫자 */
    private static boolean isUnit(JsonNode value) {
        return value != null && value.isNumber() && value.asDouble() >= 0 && value.asDouble() <= 1;
    }

    private static boolean isIntIn(JsonNode value, int min, int max) {
        return value != null
                && value.isIntegralNumber()
                && value.canConvertToInt()
                && value.asInt() >= min
                && value.asInt() <= max;
    }

    /** 글자 수(한글 한 글자를 1자로, 코드 포인트)로 센다 */
    private static boolean lengthIn(String text, int min, int max) {
        int length = text.codePointCount(0, text.length());
        return length >= min && length <= max;
    }
}
