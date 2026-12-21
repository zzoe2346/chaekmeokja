package com.chaekmeokja.acceptance.drawer;

import java.util.Collection;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 서랍 테스트가 API로 볼 수 없는 행을 읽는다: 문장 행의 책, 지운 세션의 사진 행.
 */
final class DrawerRows {

    private final JdbcTemplate jdbc;

    DrawerRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 세션(se_…)의 {@code highlights} 행마다 그 책의 공개 ID(bk_…) */
    List<String> highlightBookIds(String sessionPublicId) {
        return jdbc.queryForList("""
				SELECT b.public_id FROM highlights h
				JOIN reading_sessions s ON s.id = h.session_id
				JOIN books b ON b.id = h.book_id
				WHERE s.public_id = ?
				""", String.class, sessionPublicId);
    }

    /** 이 세션(se_…)의 {@code highlights} 행 수 */
    long highlightCount(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM highlights h JOIN reading_sessions s ON s.id = h.session_id WHERE s.public_id = ?
				""", Long.class, sessionPublicId);
    }

    /** 이 공개 ID(ph_…)들의 {@code page_images} 행 수 */
    long photoRows(Collection<String> photoPublicIds) {
        return jdbc.queryForObject("SELECT count(*) FROM page_images WHERE public_id = ANY (?)", Long.class, (Object)
                photoPublicIds.toArray(new String[0]));
    }

    /** 이 세션(se_…)의 {@code book_id}가 가리키는 책의 공개 ID. 책이 없으면 {@code null} */
    String sessionBookId(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT b.public_id FROM reading_sessions s LEFT JOIN books b ON b.id = s.book_id WHERE s.public_id = ?
				""", String.class, sessionPublicId);
    }
}
