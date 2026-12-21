package com.chaekmeokja.acceptance.reviewlookback;

import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * {@code review_drafts}·{@code page_sentences} 행을 DB에서 직접 본다.
 * "행 1개", "행 없음", "실패한 PUT 뒤 이전 draft 그대로"는 조회 API의 {@code draft}로는 행 수와 저장된 값을 가려 볼 수 없고,
 * {@code replaced} 사진은 조회에 나오지 않아 그 사진의 행이 지워졌는지 API로 볼 수 없기 때문이다.
 */
final class DraftRows {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final JdbcTemplate jdbc;

    DraftRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사진(ph_…)의 {@code review_drafts} 행 수 */
    long draftCount(String photoPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM review_drafts d JOIN page_images p ON p.id = d.image_id WHERE p.public_id = ?
				""", Long.class, photoPublicId);
    }

    /** 이 세션(se_…) 사진들의 {@code review_drafts} 행 수 */
    long draftCountOfSession(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM review_drafts d JOIN page_images p ON p.id = d.image_id
				JOIN reading_sessions s ON s.id = p.session_id WHERE s.public_id = ?
				""", Long.class, sessionPublicId);
    }

    /** 이 사진(ph_…)의 {@code review_drafts.selections}를 {@code [start, end]} 목록으로. 행이 없으면 실패 */
    List<List<Integer>> draftSelections(String photoPublicId) {
        String text = jdbc.queryForObject("""
				SELECT d.selections::text FROM review_drafts d JOIN page_images p ON p.id = d.image_id
				WHERE p.public_id = ?
				""", String.class, photoPublicId);
        List<List<Integer>> list = new ArrayList<>();
        for (JsonNode s : JSON.readTree(text)) {
            list.add(List.of(s.get("start").asInt(), s.get("end").asInt()));
        }
        return list;
    }

    /** 이 사진(ph_…)의 {@code page_sentences} 행 수 */
    long sentenceCount(String photoPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_sentences s JOIN page_images p ON p.id = s.image_id WHERE p.public_id = ?
				""", Long.class, photoPublicId);
    }
}
