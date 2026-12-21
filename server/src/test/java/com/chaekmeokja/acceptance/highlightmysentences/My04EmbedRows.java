package com.chaekmeokja.acceptance.highlightmysentences;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.function.Predicate;
import javax.sql.DataSource;
import org.springframework.context.ApplicationContext;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 임베딩 작업 테스트(MY-04 V27~V30)가 DB에서 직접 보고 만드는 것(ADR 0013).
 * <ul>
 * <li>작업: {@code embed_highlight} 작업은 워커만 읽고 API가 없다</li>
 * <li>이벤트 기록: {@code event_publication}은 Modulith가 쓰고 API가 없다. 이 세션의 {@code HighlightsConfirmed} 줄은
 * {@code serialized_event}의 {@code sessionId}(내부 ID)로 찾는다</li>
 * <li>리스너 실패: 서버 빈을 바꾸지 않고 {@code JobQueue}가 예외를 내게 하려고, 이 사용자 문장의 {@code embed_highlight}
 * 넣기만 막는 트리거를 잠시 둔다. 다른 테스트의 사용자는 막지 않는다</li>
 * <li>다시 보내기: 재시작 때의 다시 보내기를 부르는 API가 없어 Modulith의 {@code IncompleteEventPublications} 빈을 부른다.
 * 테스트 커밋은 그 라이브러리 없이 컴파일돼야 해 이름과 리플렉션으로 부른다. 이 테스트의 줄만 다시 보낸다</li>
 * </ul>
 */
final class My04EmbedRows {

    /**
     * 완료 트랜잭션 안에서 {@code Highlights.confirm}이 내는 highlight 모듈의 이벤트. highlight가 review의 {@code ReviewCompleted}를
     * 받으면 모듈이 순환해, 같은 내용({@code userId}, {@code sessionId}, {@code highlightIds})을 이 이벤트로 받는다
     */
    private static final String EVENT_TYPE = "com.chaekmeokja.highlight.HighlightsConfirmed";

    /** highlight 모듈의 리스너 줄. 모듈 패키지가 {@code com.chaekmeokja.highlight}다 */
    private static final String HIGHLIGHT_LISTENER = "com.chaekmeokja.highlight.%";

    private final JdbcTemplate jdbc;

    My04EmbedRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** {@code embed_highlight} 작업 한 줄 */
    record Job(long highlightId, String status, Long imageId) {}

    /** {@code event_publication} 한 줄 */
    record Publication(UUID id, String listenerId, Timestamp completionDate) {}

    /** 이 세션(se_…)의 내부 ID */
    long sessionInternalId(String sessionPublicId) {
        return jdbc.queryForObject("SELECT id FROM reading_sessions WHERE public_id = ?", Long.class, sessionPublicId);
    }

    /** 이 세션(se_…)에서 이 상태({@code confirmed}·{@code dismissed})인 문장의 내부 ID */
    Set<Long> highlightIds(String sessionPublicId, String reviewStatus) {
        return Set.copyOf(jdbc.queryForList("""
				SELECT h.id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.review_status = ?
				""", Long.class, sessionPublicId, reviewStatus));
    }

    /** 이 세션(se_…) 문장의 {@code embed_highlight} 작업(상태 가리지 않음) */
    List<Job> embedJobs(String sessionPublicId) {
        return jdbc.query(
                """
				SELECT j.highlight_id, j.status, j.image_id FROM processing_jobs j
				JOIN highlights h ON h.id = j.highlight_id JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND j.job_type = 'embed_highlight'
				""",
                (rs, i) -> new Job(rs.getLong(1), rs.getString(2), (Long) rs.getObject(3, Long.class)),
                sessionPublicId);
    }

    /** 이 세션(se_…)의 {@code HighlightsConfirmed} 기록 줄(받는 쪽 가리지 않음) */
    List<Publication> publications(String sessionPublicId) {
        return publications(sessionPublicId, "%");
    }

    /** 이 세션(se_…)의 {@code HighlightsConfirmed} 기록 줄 중 highlight 모듈 리스너의 것 */
    List<Publication> highlightPublications(String sessionPublicId) {
        return publications(sessionPublicId, HIGHLIGHT_LISTENER);
    }

    private List<Publication> publications(String sessionPublicId, String listenerPattern) {
        return jdbc.query(
                """
				SELECT id, listener_id, completion_date FROM event_publication
				WHERE event_type = ? AND listener_id LIKE ?
				  AND (serialized_event::jsonb ->> 'sessionId') = ?
				""",
                (rs, i) -> new Publication(rs.getObject(1, UUID.class), rs.getString(2), rs.getTimestamp(3)),
                EVENT_TYPE,
                listenerPattern,
                Long.toString(sessionInternalId(sessionPublicId)));
    }

    /**
     * 이 세션(se_…)의 highlight 리스너 줄이 실패로({@code status = FAILED}) 기록될 때까지, 길어야 {@code atMost}만큼 기다린다.
     * 리스너가 돈 뒤에 트리거를 지우려는 준비일 뿐이라 시간이 다 돼도 실패로 치지 않는다(판정은 테스트가 한다).
     */
    void awaitHighlightFailure(String sessionPublicId, Duration atMost) throws InterruptedException {
        String sessionId = Long.toString(sessionInternalId(sessionPublicId));
        Instant until = Instant.now().plus(atMost);
        while (Instant.now().isBefore(until) && failedCount(sessionId) == 0) {
            Thread.sleep(200);
        }
    }

    private int failedCount(String sessionInternalId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM event_publication
				WHERE event_type = ? AND listener_id LIKE ? AND status = 'FAILED'
				  AND (serialized_event::jsonb ->> 'sessionId') = ?
				""", Integer.class, EVENT_TYPE, HIGHLIGHT_LISTENER, sessionInternalId);
    }

    /**
     * 끝난 기록 줄을 끝나지 않은 것으로 되돌린다(같은 완료 이벤트를 다시 보내려고). 실패한 줄과 같게
     * {@code completion_date}를 비우고 {@code status}를 {@code FAILED}로 둔다.
     */
    void reopen(UUID id) {
        if (jdbc.update("UPDATE event_publication SET completion_date = NULL, status = 'FAILED' WHERE id = ?", id)
                != 1) {
            throw new IllegalStateException("준비: 기록 줄이 없다");
        }
    }

    /** 이 사용자(세션 se_…의 주인) 문장의 {@code embed_highlight} 넣기를 막는 트리거를 만든다. 이름을 돌려준다 */
    String blockEmbedJobs(String sessionPublicId) {
        long userId = jdbc.queryForObject(
                "SELECT user_id FROM reading_sessions WHERE public_id = ?", Long.class, sessionPublicId);
        String name = "my04_block_embed_" + userId;
        jdbc.execute("""
				CREATE OR REPLACE FUNCTION %1$s() RETURNS trigger LANGUAGE plpgsql AS $$
				BEGIN
				  IF NEW.job_type = 'embed_highlight'
				     AND NEW.highlight_id IN (SELECT id FROM highlights WHERE user_id = %2$d) THEN
				    RAISE EXCEPTION 'test: embed_highlight blocked';
				  END IF;
				  RETURN NEW;
				END $$
				""".formatted(name, userId));
        jdbc.execute("CREATE TRIGGER %1$s BEFORE INSERT ON processing_jobs FOR EACH ROW EXECUTE FUNCTION %1$s()"
                .formatted(name));
        return name;
    }

    /** {@link #blockEmbedJobs}가 만든 트리거와 함수를 지운다. 없으면 그냥 지나간다 */
    void unblock(String name) {
        jdbc.execute("DROP TRIGGER IF EXISTS %1$s ON processing_jobs".formatted(name));
        jdbc.execute("DROP FUNCTION IF EXISTS %1$s()".formatted(name));
    }

    /** 이 기록 줄들만 Modulith로 다시 보낸다({@code IncompleteEventPublications.resubmitIncompletePublications}) */
    static void resubmit(ApplicationContext context, Set<UUID> ids) {
        try {
            Class<?> incomplete = Class.forName("org.springframework.modulith.events.IncompleteEventPublications");
            Method identifier = Class.forName("org.springframework.modulith.events.EventPublication")
                    .getMethod("getIdentifier");
            Predicate<Object> onlyThese = publication -> {
                try {
                    return ids.contains(identifier.invoke(publication));
                } catch (IllegalAccessException | InvocationTargetException e) {
                    throw new IllegalStateException("준비: 기록 줄 ID를 읽지 못했다", e);
                }
            };
            incomplete
                    .getMethod("resubmitIncompletePublications", Predicate.class)
                    .invoke(context.getBean(incomplete), onlyThese);
        } catch (ReflectiveOperationException e) {
            throw new IllegalStateException("준비: 이벤트를 다시 보내지 못했다", e);
        }
    }
}
