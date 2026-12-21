package com.chaekmeokja.acceptance.reviewlookback;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 완료의 멱등성 장부({@code idempotency_keys}) 줄을 DB에서 직접 보고 넣는다
 * (ADR 0010). 장부는 읽는 API가 없고, 처리 중({@code processing}) 줄은 요청이 끝나기 전 잠깐만 있어 API로 붙잡아 둘 수 없다.
 * 엔드포인트 이름은 {@code review-complete}다.
 */
final class IdempotencyRows {

    static final String ENDPOINT = "review-complete";

    private final JdbcTemplate jdbc;

    IdempotencyRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 장부 한 줄. {@code response}는 jsonb를 글로 */
    record Row(String requestHash, String status, String response, Instant expiresAt, Instant createdAt) {}

    /** 이 사용자(us_…)의 이 키로 된 완료 장부 줄들. PK라 0개나 1개다 */
    List<Row> of(String userPublicId, String key) {
        return jdbc.query(
                """
				SELECT k.request_hash, k.status, k.response::text AS response, k.expires_at, k.created_at
				FROM idempotency_keys k JOIN users u ON u.id = k.user_id
				WHERE u.public_id = ? AND k.endpoint = ? AND k.key = ?
				""",
                (rs, i) -> new Row(
                        rs.getString("request_hash"),
                        rs.getString("status"),
                        rs.getString("response"),
                        instant(rs.getTimestamp("expires_at")),
                        instant(rs.getTimestamp("created_at"))),
                userPublicId,
                ENDPOINT,
                key);
    }

    /**
     * 이 사용자(us_…)의 이 키로 {@code processing} 줄을 넣는다. 다른 요청이 처리하는 도중인 장면이다.
     * {@code request_hash}는 구현이 정하는 값이라 알 수 없어 임의 글을 넣는다({@code processing}이면 지문을 보기 전에
     * {@code 409}다).
     */
    void insertProcessing(String userPublicId, String key, Instant createdAt, Instant expiresAt) {
        jdbc.update("""
				INSERT INTO idempotency_keys (user_id, endpoint, key, request_hash, status, response, expires_at, created_at)
				SELECT u.id, ?, ?, 'test-processing', 'processing', NULL, ?, ? FROM users u WHERE u.public_id = ?
				""", ENDPOINT, key, Timestamp.from(expiresAt), Timestamp.from(createdAt), userPublicId);
    }

    private static Instant instant(Timestamp timestamp) {
        return timestamp == null ? null : timestamp.toInstant();
    }
}
