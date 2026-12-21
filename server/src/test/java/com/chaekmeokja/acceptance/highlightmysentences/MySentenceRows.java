package com.chaekmeokja.acceptance.highlightmysentences;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * {@code highlights} 행을 DB에서 직접 읽고 바꾼다.
 * <ul>
 * <li>문장 ID 찾기: 완료 응답은 {@code confirmed} ID만 주고 글과 짝짓지 않으며, {@code dismissed} 행은 읽는 API가 없다</li>
 * <li>순서: 같은 시각에 남긴 문장의 순서({@code id} 내림차순)는 내부 {@code id}로만 정해진다</li>
 * <li>지우기·고치기: DELETE·PATCH API는 이 단위 뒤에 생긴다. 목록이 그 결과를 어떻게 보이는지만 보려고 칸을 직접 쓴다</li>
 * </ul>
 */
final class MySentenceRows {

    private final JdbcTemplate jdbc;

    MySentenceRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 세션(se_…)에서 이 상태({@code confirmed}·{@code dismissed})이고 원문이 이 글인 문장의 ID(hl_…) */
    String id(String sessionPublicId, String reviewStatus, String text) {
        List<String> ids = jdbc.queryForList("""
				SELECT h.public_id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.review_status = ? AND h.text = ?
				""", String.class, sessionPublicId, reviewStatus, text);
        if (ids.size() != 1) {
            throw new IllegalStateException("준비: 문장이 하나가 아니다 " + ids.size() + " " + reviewStatus);
        }
        return ids.get(0);
    }

    /** 이 세션(se_…)의 {@code confirmed} 문장 중 원문이 이 글인 것의 ID(hl_…) */
    String confirmed(String sessionPublicId, String text) {
        return id(sessionPublicId, "confirmed", text);
    }

    /** 이 문장(hl_…)의 내부 {@code id} */
    long internalId(String publicId) {
        return jdbc.queryForObject("SELECT id FROM highlights WHERE public_id = ?", Long.class, publicId);
    }

    /** 이 문장(hl_…)을 지운 것으로({@code deleted_at}) */
    void markDeleted(String publicId, Instant at) {
        update("UPDATE highlights SET deleted_at = ? WHERE public_id = ?", Timestamp.from(at), publicId);
    }

    /** 이 문장(hl_…)을 직접 고친 것으로({@code edited_text}, {@code edit_method = manual}) */
    void markEdited(String publicId, String editedText) {
        update(
                "UPDATE highlights SET edited_text = ?, edit_method = 'manual' WHERE public_id = ?",
                editedText,
                publicId);
    }

    private void update(String sql, Object... args) {
        if (jdbc.update(sql, args) != 1) {
            throw new IllegalStateException("준비: 문장 행이 없다");
        }
    }
}
