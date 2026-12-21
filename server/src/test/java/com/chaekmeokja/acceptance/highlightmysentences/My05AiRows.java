package com.chaekmeokja.acceptance.highlightmysentences;

import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * AI로 고치기 테스트가 DB에서 직접 읽고 바꾸는 것.
 * <ul>
 * <li>범위로 고른 문장 ID 찾기: 완료 응답은 문장 ID를 글·{@code idx}와 짝짓지 않는다</li>
 * <li>문장 행: "DB 글·{@code text_version} 그대로"(저장하지 않음)는 API로는 볼 수 없다</li>
 * <li>하루 횟수({@code ai_correction_usage}): 읽는 API가 없다</li>
 * </ul>
 */
final class My05AiRows {

    private final JdbcTemplate jdbc;

    My05AiRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 세션(se_…)에서 페이지 문장 {@code start}번부터 고른 {@code confirmed} 문장의 ID(hl_…) */
    String fromIdx(String sessionPublicId, int start) {
        return one(jdbc.queryForList("""
				SELECT h.public_id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.review_status = 'confirmed' AND h.sentence_start_idx = ?
				""", String.class, sessionPublicId, start));
    }

    /** 이 세션(se_…)의 직접 입력 문장 ID(hl_…), 글로 찾는다 */
    String manual(String sessionPublicId, String text) {
        return one(jdbc.queryForList("""
				SELECT h.public_id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.mark_type = 'manual' AND h.text = ?
				""", String.class, sessionPublicId, text));
    }

    /** 이 문장(hl_…)의 {@code text}·{@code edited_text}·{@code edit_method}·{@code text_version}·{@code deleted_at} */
    Map<String, Object> highlight(String publicId) {
        return jdbc.queryForMap("""
				SELECT text, edited_text, edit_method, text_version, deleted_at FROM highlights WHERE public_id = ?
				""", publicId);
    }

    /** 이 사용자(us_…)의 이 날짜(UTC) AI로 고치기 횟수. 줄이 없으면 null */
    Integer usage(String userPublicId, LocalDate day) {
        List<Integer> counts = jdbc.queryForList("""
				SELECT u.count FROM ai_correction_usage u JOIN users s ON s.id = u.user_id
				WHERE s.public_id = ? AND u.usage_date = ?
				""", Integer.class, userPublicId, day);
        return counts.isEmpty() ? null : counts.get(0);
    }

    private static String one(List<String> ids) {
        if (ids.size() != 1) {
            throw new IllegalStateException("준비: 문장이 하나가 아니다 " + ids.size());
        }
        return ids.get(0);
    }
}
