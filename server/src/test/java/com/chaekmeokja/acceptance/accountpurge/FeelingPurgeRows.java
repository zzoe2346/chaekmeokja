package com.chaekmeokja.acceptance.accountpurge;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 계정 완전 삭제 뒤 {@code highlight_feelings}(문장 감상) 행을 센다. 지운 계정은 로그인할 수 없고 행이 지워졌는지 읽는 API가 없어, 내부
 * 사용자 ID와 내부 문장 ID로 센다. {@link PurgeRows}는 머지된 파일이라 고치지 않고 따로 둔다.
 */
final class FeelingPurgeRows {

    private final JdbcTemplate jdbc;

    FeelingPurgeRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사용자(내부 ID)의 {@code highlight_feelings} 행 수 */
    long countOfUser(long userId) {
        return jdbc.queryForObject("SELECT count(*) FROM highlight_feelings WHERE user_id = ?", Long.class, userId);
    }

    /** {@code highlight_id}가 이 문장들(내부 ID) 가운데 하나인 {@code highlight_feelings} 행 수 */
    long countOfHighlights(List<Long> highlightIds) {
        long count = 0;
        for (Long id : highlightIds) {
            count += jdbc.queryForObject(
                    "SELECT count(*) FROM highlight_feelings WHERE highlight_id = ?", Long.class, id);
        }
        return count;
    }
}
