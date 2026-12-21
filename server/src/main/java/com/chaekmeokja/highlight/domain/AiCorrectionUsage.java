package com.chaekmeokja.highlight.domain;

import java.sql.Timestamp;
import java.time.Instant;
import java.time.LocalDate;
import java.util.Optional;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/**
 * AI로 고치기 하루 횟수({@code ai_correction_usage}, P-MY-03). 한 문장으로 올려 동시 요청도 한도를 넘지 않는다(R1).
 */
@Repository
public class AiCorrectionUsage {

    private final JdbcClient jdbc;

    AiCorrectionUsage(JdbcClient jdbc) {
        this.jdbc = jdbc;
    }

    /** 그날 횟수를 1 올린다. 이미 한도면 올리지 않고 빈 값 */
    public Optional<Integer> increment(long userId, LocalDate day, int limit, Instant now) {
        return jdbc.sql("""
				INSERT INTO ai_correction_usage (user_id, usage_date, count, updated_at) VALUES (:userId, :day, 1, :now)
				ON CONFLICT (user_id, usage_date) DO UPDATE
				  SET count = ai_correction_usage.count + 1, updated_at = EXCLUDED.updated_at
				  WHERE ai_correction_usage.count < :limit
				RETURNING count
				""")
                .param("userId", userId)
                .param("day", day)
                .param("now", Timestamp.from(now))
                .param("limit", limit)
                .query(Integer.class)
                .optional();
    }
}
