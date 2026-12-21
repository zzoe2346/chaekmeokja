package com.chaekmeokja.acceptance.highlightmysentences;

import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 감상 행과 이벤트 기록을 DB에서 직접 센다.
 * <ul>
 * <li>감상 행 수({@code highlight_feelings}): "같은 본문을 두 번 보내도 하나", "세 칸이 비면 지운다"는 행이 몇 개인지로만 보인다.
 * 응답은 문장 하나에 감상 하나만 보여 주므로 행이 둘이어도 API로는 알 수 없다</li>
 * <li>이벤트 기록({@code event_publication}): Modulith가 쓰고 읽는 API가 없다. 감상 글이 이벤트에 실리지 않았는지 본다</li>
 * </ul>
 */
final class FeelRows {

    private final JdbcTemplate jdbc;

    FeelRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 문장(hl_…)의 {@code highlight_feelings} 행 수 */
    long countOf(String highlightPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM highlight_feelings f JOIN highlights h ON h.id = f.highlight_id
				WHERE h.public_id = ?
				""", Long.class, highlightPublicId);
    }

    /** {@code serialized_event}에 이 글이 든 {@code event_publication} 줄 수 */
    long eventsContaining(String text) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM event_publication WHERE strpos(serialized_event, ?) > 0", Long.class, text);
    }
}
