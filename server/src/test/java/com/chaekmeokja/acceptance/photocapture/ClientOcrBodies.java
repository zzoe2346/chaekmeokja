package com.chaekmeokja.acceptance.photocapture;

import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import tools.jackson.databind.json.JsonMapper;

/**
 * 사진 등록의 {@code clientOcr} 본문.
 * <p>
 * 모두 고칠 수 있는 맵·목록({@link LinkedHashMap}, {@link ArrayList})으로 돌려준다. 테스트는 올바른 본문을 받아 한 칸만 바꿔 보낸다.
 * 칸 순서가 정해져 있어 같은 본문은 늘 같은 바이트로 직렬화된다(같은 키 지문, ADR 0010).
 */
final class ClientOcrBodies {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private ClientOcrBodies() {}

    /** 줄 2개, 줄마다 단어 상자가 있는 올바른 version 1. 단어 글을 공백 하나로 이으면 줄 글이다 */
    static Map<String, Object> valid() {
        List<Map<String, Object>> first = new ArrayList<>(List.of(
                word("우리는", box(0.08, 0.12, 0.09, 0.03)),
                word("매일", box(0.18, 0.12, 0.06, 0.03)),
                word("많은", box(0.25, 0.12, 0.06, 0.03)),
                word("글을", box(0.32, 0.12, 0.06, 0.03)),
                word("읽는다.", box(0.39, 0.12, 0.1, 0.03))));
        List<Map<String, Object>> second = new ArrayList<>(List.of(
                word("밑줄", box(0.08, 0.16, 0.07, 0.03)),
                word("친", box(0.16, 0.16, 0.03, 0.03)),
                word("문장은", box(0.2, 0.16, 0.09, 0.03)),
                word("오래", box(0.3, 0.16, 0.06, 0.03)),
                word("남는다", box(0.37, 0.16, 0.09, 0.03))));
        return withLines(new ArrayList<>(List.of(
                line("우리는 매일 많은 글을 읽는다.", box(0.08, 0.12, 0.81, 0.03), first),
                line("밑줄 친 문장은 오래 남는다", box(0.08, 0.16, 0.7, 0.03), second))));
    }

    /** 이 줄들을 가진 version 1(engine, 이미지 크기는 예시 값) */
    static Map<String, Object> withLines(List<Map<String, Object>> lines) {
        Map<String, Object> ocr = new LinkedHashMap<>();
        ocr.put("version", 1);
        ocr.put("engine", "apple-vision");
        ocr.put("imageWidth", 1536);
        ocr.put("imageHeight", 2048);
        ocr.put("lines", lines);
        return ocr;
    }

    /** 줄 하나(신뢰도 0.95) */
    static Map<String, Object> line(String text, Map<String, Object> box, List<Map<String, Object>> words) {
        Map<String, Object> line = new LinkedHashMap<>();
        line.put("text", text);
        line.put("confidence", 0.95);
        line.put("box", box);
        line.put("words", words);
        return line;
    }

    /** 단어 하나 */
    static Map<String, Object> word(String text, Map<String, Object> box) {
        Map<String, Object> word = new LinkedHashMap<>();
        word.put("text", text);
        word.put("box", box);
        return word;
    }

    /** 상자. 잘못된 값(문자열 등)도 넣을 수 있게 {@code Object}로 받는다 */
    static Map<String, Object> box(Object x, Object y, Object w, Object h) {
        Map<String, Object> box = new LinkedHashMap<>();
        box.put("x", x);
        box.put("y", y);
        box.put("w", w);
        box.put("h", h);
        return box;
    }

    /**
     * 같은 단어를 {@code wordCount}개 공백으로 이은 줄(세로 위치 {@code y}). 단어 상자는 왼쪽부터 0.008 간격, 너비 0.007이라 121개까지 0~1
     * 안이다.
     */
    static Map<String, Object> lineOfWords(int wordCount, String wordText, double y) {
        List<Map<String, Object>> words = new ArrayList<>();
        List<String> texts = new ArrayList<>();
        for (int i = 0; i < wordCount; i++) {
            words.add(word(wordText, box(round3(i * 0.008), y, 0.007, 0.002)));
            texts.add(wordText);
        }
        return line(String.join(" ", texts), box(0.0, y, 0.97, 0.002), words);
    }

    /** 첫 줄 */
    @SuppressWarnings("unchecked")
    static Map<String, Object> firstLine(Map<String, Object> ocr) {
        return ((List<Map<String, Object>>) ocr.get("lines")).get(0);
    }

    /** 첫 줄의 첫 단어 */
    @SuppressWarnings("unchecked")
    static Map<String, Object> firstWord(Map<String, Object> ocr) {
        return ((List<Map<String, Object>>) firstLine(ocr).get("words")).get(0);
    }

    /** 줄이나 단어의 상자(고치면 본문이 바뀐다) */
    @SuppressWarnings("unchecked")
    static Map<String, Object> boxOf(Map<String, Object> lineOrWord) {
        return (Map<String, Object>) lineOrWord.get("box");
    }

    /** 압축 JSON(공백 없음)으로 직렬화한 바이트 수 */
    static int serializedBytes(Map<String, Object> ocr) {
        return JSON.writeValueAsBytes(ocr).length;
    }

    /**
     * 모양은 맞고 압축 JSON으로 직렬화하면 꼭 {@code bytes} 바이트인 version 1. 줄마다 단어 100개("abcd", 줄 글 499자 ASCII)이고, 남는 바이트는
     * 모르는 칸 {@code padding}의 글로 채운다. 글이 모두 ASCII라 글자 수와 바이트 수가 같다.
     */
    static Map<String, Object> ofSerializedBytes(int bytes) {
        List<Map<String, Object>> lines = new ArrayList<>();
        Map<String, Object> ocr = withLines(lines);
        ocr.put("padding", "");
        while (true) {
            lines.add(lineOfWords(100, "abcd", round3(lines.size() * 0.003)));
            if (serializedBytes(ocr) > bytes) {
                lines.remove(lines.size() - 1);
                break;
            }
        }
        ocr.put("padding", "x".repeat(bytes - serializedBytes(ocr)));
        if (serializedBytes(ocr) != bytes || lines.size() > 300) {
            throw new IllegalStateException("clientOcr를 " + bytes + "바이트로 맞추지 못했다");
        }
        return ocr;
    }

    /** 소수 3자리로 반올림(직렬화가 0.07200000000000001처럼 길어지지 않게) */
    static double round3(double value) {
        return BigDecimal.valueOf(value).setScale(3, RoundingMode.HALF_UP).doubleValue();
    }
}
