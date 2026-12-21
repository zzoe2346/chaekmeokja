package com.chaekmeokja.acceptance.photocapture;

import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 다시 찍기의 결과를 DB에서 직접 본다. {@code replaced_by}, 순서 자리의 살아 있는 사진 수, {@code storage_deletions}는
 * 읽는 API가 없기 때문이다({@code page_images}·{@code storage_deletions}).
 */
final class RetakeRows {

    private final JdbcTemplate jdbc;

    RetakeRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사진(ph_…)의 {@code replaced_by}가 가리키는 사진의 public_id. 없으면 null */
    String replacedBy(String photoPublicId) {
        return jdbc.query("""
				SELECT n.public_id FROM page_images o LEFT JOIN page_images n ON n.id = o.replaced_by
				WHERE o.public_id = ?
				""", rs -> rs.next() ? rs.getString(1) : null, photoPublicId);
    }

    /** 이 사진(ph_…) 행의 {@code shot_order} */
    int shotOrder(String photoPublicId) {
        return jdbc.queryForObject(
                "SELECT shot_order FROM page_images WHERE public_id = ?", Integer.class, photoPublicId);
    }

    /** 이 세션(se_…)의 이 {@code shot_order} 자리에 있는 살아 있는({@code replaced}가 아닌) 사진 행 수 */
    long liveCountAt(String sessionPublicId, int shotOrder) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_images p JOIN reading_sessions s ON s.id = p.session_id
				WHERE s.public_id = ? AND p.shot_order = ? AND p.status <> 'replaced'
				""", Long.class, sessionPublicId, shotOrder);
    }

    /** {@code storage_deletions}에 이 키가 있는 줄 수 */
    long deletionsOf(String storageKey) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM storage_deletions WHERE storage_key = ?", Long.class, storageKey);
    }
}
