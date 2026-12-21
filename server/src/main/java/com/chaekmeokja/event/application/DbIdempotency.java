package com.chaekmeokja.event.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.event.Idempotency;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * {@link Idempotency}의 DB 구현. 줄 하나를 SQL로 다룬다(ON CONFLICT, 조건부 UPDATE).
 */
@Service
class DbIdempotency implements Idempotency {

    private static final String PROCESSING = "processing";

    private static final String DONE = "done";

    private final NamedParameterJdbcTemplate jdbc;

    private final PolicyProperties policies;

    private final Clock clock;

    private final TransactionTemplate newTx;

    DbIdempotency(
            NamedParameterJdbcTemplate jdbc,
            PolicyProperties policies,
            Clock clock,
            PlatformTransactionManager transactions) {
        this.jdbc = jdbc;
        this.policies = policies;
        this.clock = clock;
        this.newTx = new TransactionTemplate(transactions);
        this.newTx.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
    }

    @Override
    public Optional<String> begin(long userId, String endpoint, String key, String requestHash) {
        return newTx.execute(status -> {
            Instant now = clock.instant();
            MapSqlParameterSource p = params(userId, endpoint, key)
                    .addValue("hash", requestHash)
                    .addValue("now", Timestamp.from(now))
                    .addValue("expires", Timestamp.from(now.plus(policies.idempotencyTtl())));
            int inserted = jdbc.update("""
					INSERT INTO idempotency_keys (user_id, endpoint, key, request_hash, status, expires_at, created_at)
					VALUES (:userId, :endpoint, :key, :hash, 'processing', :expires, :now)
					ON CONFLICT (user_id, endpoint, key) DO NOTHING
					""", p);
            if (inserted == 1) {
                return Optional.<String>empty();
            }
            // 보관 기간이 지난 줄은 없는 것으로 보고 덮는다(ADR 0010, 청소 작업은 미룬다)
            int overwritten = jdbc.update("""
					UPDATE idempotency_keys
					SET request_hash = :hash, status = 'processing', response = NULL, expires_at = :expires, created_at = :now
					WHERE user_id = :userId AND endpoint = :endpoint AND key = :key AND expires_at <= :now
					""", p);
            if (overwritten == 1) {
                return Optional.<String>empty();
            }
            List<Map<String, Object>> rows = jdbc.queryForList("""
					SELECT request_hash, status, response::text AS response FROM idempotency_keys
					WHERE user_id = :userId AND endpoint = :endpoint AND key = :key
					""", p);
            if (rows.isEmpty()) {
                // 그 사이 실패한 쪽이 줄을 지웠다. 앱이 다시 보내면 처음부터 처리한다
                throw new BusinessException(ErrorCode.IDEMPOTENCY_IN_PROGRESS);
            }
            Map<String, Object> row = rows.get(0);
            // 처리 중이면 지문보다 먼저 409(앱은 잠시 뒤 다시 보낸다)
            if (!DONE.equals(row.get("status"))) {
                throw new BusinessException(ErrorCode.IDEMPOTENCY_IN_PROGRESS);
            }
            if (!requestHash.equals(row.get("request_hash"))) {
                throw new BusinessException(ErrorCode.IDEMPOTENCY_KEY_REUSED);
            }
            return Optional.of((String) row.get("response"));
        });
    }

    @Override
    @Transactional
    public void complete(long userId, String endpoint, String key, String responseJson) {
        jdbc.update("""
				UPDATE idempotency_keys SET status = 'done', response = CAST(:response AS jsonb)
				WHERE user_id = :userId AND endpoint = :endpoint AND key = :key AND status = 'processing'
				""", params(userId, endpoint, key).addValue("response", responseJson));
    }

    @Override
    public void release(long userId, String endpoint, String key) {
        newTx.executeWithoutResult(
                status -> jdbc.update("""
				DELETE FROM idempotency_keys
				WHERE user_id = :userId AND endpoint = :endpoint AND key = :key AND status = :processing
				""", params(userId, endpoint, key).addValue("processing", PROCESSING)));
    }

    private static MapSqlParameterSource params(long userId, String endpoint, String key) {
        return new MapSqlParameterSource()
                .addValue("userId", userId)
                .addValue("endpoint", endpoint)
                .addValue("key", key);
    }
}
