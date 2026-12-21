package com.chaekmeokja.sample.application;

import com.chaekmeokja.review.NewPageSentence;
import java.io.IOException;
import java.io.InputStream;
import java.io.UncheckedIOException;
import java.util.ArrayList;
import java.util.List;
import org.springframework.core.io.ClassPathResource;
import org.springframework.stereotype.Component;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 예시 책의 한 쪽: 「서시」 조판 그림({@code sample/seosi.jpg})과 그 문장·위치({@code sample/seosi.json}). 서버가 뜰 때 한 번 읽는다.
 * <p>
 * 표시와 추천은 여기서 정한다: 첫 문장(idx 0)은 밑줄로 표시한 문장, 둘째 문장(idx 1)은 AI 추천 1순위. 나머지는 표시·순위가 없다.
 * 둘이 붙어 있어 되짚어 보기 안내가 "묶기"를 해 보게 한다.
 */
@Component
class SamplePage {

    static final String CONTENT_TYPE = "image/jpeg";

    private static final int MARKED_IDX = 0;

    private static final int RECOMMENDED_IDX = 1;

    private static final String PROMPT_VERSION = "sample";

    private final byte[] jpeg;

    private final List<NewPageSentence> sentences;

    SamplePage(JsonMapper json) {
        this.jpeg = read("sample/seosi.jpg");
        JsonNode root = json.readTree(read("sample/seosi.json"));
        List<NewPageSentence> rows = new ArrayList<>();
        for (JsonNode node : root) {
            int idx = node.get("idx").asInt();
            JsonNode bbox = node.get("bbox");
            boolean marked = idx == MARKED_IDX;
            boolean recommended = idx == RECOMMENDED_IDX;
            rows.add(new NewPageSentence(
                    idx,
                    node.get("text").asString(),
                    bbox == null || bbox.isNull() ? null : json.writeValueAsString(bbox),
                    recommended ? 1 : null,
                    recommended ? PROMPT_VERSION : null,
                    marked ? "underline" : null,
                    marked ? 0 : null,
                    marked ? "opencv" : null));
        }
        this.sentences = List.copyOf(rows);
    }

    byte[] jpeg() {
        return jpeg.clone();
    }

    List<NewPageSentence> sentences() {
        return sentences;
    }

    private static byte[] read(String path) {
        try (InputStream in = new ClassPathResource(path).getInputStream()) {
            return in.readAllBytes();
        } catch (IOException e) {
            throw new UncheckedIOException("예시 책 파일을 읽지 못했다: " + path, e);
        }
    }
}
