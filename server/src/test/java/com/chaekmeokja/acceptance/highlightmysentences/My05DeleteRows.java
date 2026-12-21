package com.chaekmeokja.acceptance.highlightmysentences;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 지우기 테스트가 DB에서 직접 하는 일( 머리말).
 * <ul>
 * <li>{@code deleted_at} 읽기: "다시 지워도 그대로"는 API가 내보내지 않는 칸이다</li>
 * <li>임베딩 넣기: 임베딩은 워커가 쓰고 이번에는 워커가 없다. 그래서 테스트가 SQL로 넣는다</li>
 * </ul>
 */
final class My05DeleteRows {

    /** 임베딩 모델(ADR 0025). 연관 후보는 대상과 같은 모델끼리만이다 */
    static final String EMBEDDING_MODEL = "voyage-4-lite";

    private static final int DIMENSIONS = 1024;

    private final JdbcTemplate jdbc;

    My05DeleteRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 문장(hl_…)의 {@code deleted_at}. 안 지웠으면 null */
    Instant deletedAt(String publicId) {
        List<Timestamp> at =
                jdbc.queryForList("SELECT deleted_at FROM highlights WHERE public_id = ?", Timestamp.class, publicId);
        if (at.size() != 1) {
            throw new IllegalStateException("준비: 문장 행이 하나가 아니다 " + at.size());
        }
        return at.get(0) == null ? null : at.get(0).toInstant();
    }

    /** 이 문장(hl_…)에 임베딩을 넣는다. 앞 칸들만 이 값이고 나머지 1024차원까지는 0이다 */
    void embed(String publicId, double... leading) {
        StringBuilder vector = new StringBuilder("[");
        for (int i = 0; i < DIMENSIONS; i++) {
            if (i > 0) {
                vector.append(',');
            }
            vector.append(i < leading.length ? leading[i] : 0.0);
        }
        vector.append(']');
        int updated = jdbc.update(
                "UPDATE highlights SET embedding = ?::vector, embedding_model = ? WHERE public_id = ?",
                vector.toString(),
                EMBEDDING_MODEL,
                publicId);
        if (updated != 1) {
            throw new IllegalStateException("준비: 문장 행이 없다");
        }
    }
}
