package com.chaekmeokja.acceptance.highlightmysentences;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.StringJoiner;
import java.util.concurrent.locks.LockSupport;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 고치기가 남긴 {@code highlights} 칸과 {@code embed_highlight} 작업을 DB에서 읽고, API가 없는 쪽을 대신 쓴다.
 * <ul>
 * <li>읽기: {@code text_version}·{@code edit_method}·원문 {@code text}와 작업 행은 응답에 나오지 않는다</li>
 * <li>작업 완료·작업 넣기: 워커와 되짚어 보기 완료의 리스너(다음 단위)가 하는 일이라 API가 없다</li>
 * <li>임베딩 쓰기: 워커가 아직 없어 워커가 지킬 UPDATE를 그대로 한다</li>
 * </ul>
 * 문장은 내부 {@code id}로 가리킨다. 책을 지운 뒤에도 "행이 없다"를 물을 수 있게.
 */
final class My05EditRows {

    static final int DIMENSIONS = 1024;

    private final JdbcTemplate jdbc;

    My05EditRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    int textVersion(long highlightId) {
        return jdbc.queryForObject("SELECT text_version FROM highlights WHERE id = ?", Integer.class, highlightId);
    }

    String editedText(long highlightId) {
        return jdbc.queryForObject("SELECT edited_text FROM highlights WHERE id = ?", String.class, highlightId);
    }

    String editMethod(long highlightId) {
        return jdbc.queryForObject("SELECT edit_method FROM highlights WHERE id = ?", String.class, highlightId);
    }

    String originalText(long highlightId) {
        return jdbc.queryForObject("SELECT text FROM highlights WHERE id = ?", String.class, highlightId);
    }

    boolean highlightExists(long highlightId) {
        return jdbc.queryForObject("SELECT count(*) FROM highlights WHERE id = ?", Integer.class, highlightId) == 1;
    }

    boolean hasEmbedding(long highlightId) {
        return jdbc.queryForObject(
                "SELECT embedding IS NOT NULL FROM highlights WHERE id = ?", Boolean.class, highlightId);
    }

    /** 이 문장의 {@code embed_highlight} 작업 중 {@code queued} 수 */
    int queuedEmbedJobs(long highlightId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM processing_jobs
				WHERE highlight_id = ? AND job_type = 'embed_highlight' AND status = 'queued'
				""", Integer.class, highlightId);
    }

    /** 이 문장의 {@code embed_highlight} 작업 수(상태 무관) */
    int embedJobs(long highlightId) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM processing_jobs WHERE highlight_id = ? AND job_type = 'embed_highlight'",
                Integer.class,
                highlightId);
    }

    /** 이 문장의 {@code embed_highlight} 작업 행들({@code id}·{@code status}·{@code image_id}·{@code attempts}·{@code run_after}) */
    List<Map<String, Object>> embedJobRows(long highlightId) {
        return jdbc.queryForList("""
				SELECT id, status, image_id, attempts, run_after FROM processing_jobs
				WHERE highlight_id = ? AND job_type = 'embed_highlight' ORDER BY id
				""", highlightId);
    }

    /** 작업 행(내부 id)이 남아 있나 */
    boolean jobExists(long jobId) {
        return jdbc.queryForObject("SELECT count(*) FROM processing_jobs WHERE id = ?", Integer.class, jobId) == 1;
    }

    /** 워커가 이 문장의 {@code queued} 작업을 마친 것으로({@code done}). 워커가 아직 없어 대신한다 */
    void finishEmbedJobs(long highlightId) {
        jdbc.update("""
				UPDATE processing_jobs SET status = 'done', updated_at = now()
				WHERE highlight_id = ? AND job_type = 'embed_highlight' AND status = 'queued'
				""", highlightId);
    }

    /**
     * 이 문장에 {@code queued} {@code embed_highlight} 작업 하나를 넣는다. 되짚어 보기 완료가 작업을 넣는 리스너는 다음 단위라,
     * "고치기 전에 이미 작업이 있다"는 사전 상태를 API로 만들 수 없다(임베딩 작업의 행 모양 그대로).
     */
    void insertQueuedEmbedJob(long highlightId, Timestamp now) {
        jdbc.update("""
				INSERT INTO processing_jobs (job_type, highlight_id, status, attempts, run_after, created_at, updated_at)
				VALUES ('embed_highlight', ?, 'queued', 0, ?, ?, ?)
				""", highlightId, now, now, now);
    }

    /**
     * 워커 흉내: 읽은 버전이 그대로이고 지우지 않은 문장에만 임베딩을 쓴다. 바뀐 행 수를 돌려준다.
     */
    int workerWritesEmbedding(long highlightId, int readVersion, String vectorLiteral) {
        return jdbc.update("""
				UPDATE highlights SET embedding = ?::vector, embedding_model = 'voyage-4-lite', embedded_text_version = ?
				WHERE id = ? AND text_version = ? AND deleted_at IS NULL
				""", vectorLiteral, readVersion, highlightId, readVersion);
    }

    /**
     * 되짚어 보기 완료가 넣은 이 세션(se_…) 확정 문장의 {@code embed_highlight} 작업을 기다렸다가 지운다. 완료 리스너는 커밋 뒤
     * 따로 돌아 언제 끝날지 모르니, 확정 문장 수만큼 작업이 생길 때까지 기다린다. 고치기 테스트가 "작업 없음"에서
     * 시작하도록 하는 준비다.
     */
    void clearReviewEmbedJobs(String sessionPublicId) {
        String highlightsOfSession = """
				SELECT h.id FROM highlights h JOIN reading_sessions s ON s.id = h.session_id
				WHERE s.public_id = ? AND h.review_status = 'confirmed'
				""";
        int confirmed = jdbc.queryForObject(
                "SELECT count(*) FROM (" + highlightsOfSession + ") t", Integer.class, sessionPublicId);
        String jobsOfSession = "FROM processing_jobs WHERE job_type = 'embed_highlight' AND highlight_id IN ("
                + highlightsOfSession + ")";
        Instant deadline = Instant.now().plus(Duration.ofSeconds(10));
        while (jdbc.queryForObject("SELECT count(*) " + jobsOfSession, Integer.class, sessionPublicId) < confirmed) {
            if (Instant.now().isAfter(deadline)) {
                throw new IllegalStateException("준비: 완료가 넣는 임베딩 작업이 생기지 않았다");
            }
            LockSupport.parkNanos(Duration.ofMillis(20).toNanos());
        }
        jdbc.update("DELETE " + jobsOfSession, sessionPublicId);
    }

    /** 첫 칸만 1이고 나머지가 0인 1024차원 벡터 글({@code '[1,0,…]'}) */
    static String unitVector() {
        StringJoiner joiner = new StringJoiner(",", "[", "]");
        joiner.add("1");
        for (int i = 1; i < DIMENSIONS; i++) {
            joiner.add("0");
        }
        return joiner.toString();
    }
}
