package com.chaekmeokja.acceptance.photocapture;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 사진 행을 DB에서 직접 본다. 이 단위에는 사진 목록 API가 없어 "사진 행 없음"과 "{@code clientOcr}를 그대로 저장"을
 * API로 확인할 수 없기 때문이다({@code page_images}).
 */
final class PhotoRows {

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final JdbcTemplate jdbc;

    PhotoRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사용자(us_…)의 사진 행 수 */
    long countOfUser(String userPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_images p JOIN users u ON u.id = p.user_id WHERE u.public_id = ?
				""", Long.class, userPublicId);
    }

    /** 이 사진(ph_…)의 {@code client_ocr} */
    JsonNode clientOcr(String photoPublicId) {
        String text = jdbc.queryForObject(
                "SELECT client_ocr::text FROM page_images WHERE public_id = ?", String.class, photoPublicId);
        return text == null ? JSON.nullNode() : JSON.readTree(text);
    }

    /** 이 세션(se_…)의 사진 행 수(상태와 상관없이) */
    long countOfSession(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_images p JOIN reading_sessions s ON s.id = p.session_id WHERE s.public_id = ?
				""", Long.class, sessionPublicId);
    }

    /** 이 세션(se_…)의 살아 있는({@code replaced}가 아닌) 사진 행 수 */
    long liveCountOfSession(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_images p JOIN reading_sessions s ON s.id = p.session_id
				WHERE s.public_id = ? AND p.status <> 'replaced'
				""", Long.class, sessionPublicId);
    }

    /** 이 사진(ph_…) 행의 {@code status}. 사진 하나를 읽는 API가 이 단위에 없어 DB로 본다 */
    String status(String photoPublicId) {
        return jdbc.queryForObject("SELECT status FROM page_images WHERE public_id = ?", String.class, photoPublicId);
    }

    /** 이 사진(ph_…) 행의 {@code page_number}. 없으면 null. 남이 고치려 한 뒤 그대로인지 보려고 DB로 본다 */
    Integer pageNumber(String photoPublicId) {
        return jdbc.queryForObject(
                "SELECT page_number FROM page_images WHERE public_id = ?", Integer.class, photoPublicId);
    }

    /**
     * 이 사진(ph_…)의 작업 행들({@code processing_jobs.image_id → page_images.id}). 큐를 읽는 API가 없어(가져가기는 워커)
     * DB로 본다({@code processing_jobs}).
     */
    List<JobRow> jobsOfPhoto(String photoPublicId) {
        return jdbc.query(
                """
				SELECT j.job_type, j.status, j.attempts FROM processing_jobs j JOIN page_images p ON p.id = j.image_id
				WHERE p.public_id = ?
				""",
                (rs, n) -> new JobRow(rs.getString("job_type"), rs.getString("status"), rs.getInt("attempts")),
                photoPublicId);
    }

    /** {@code processing_jobs} 한 줄에서 테스트가 보는 칸 */
    record JobRow(String jobType, String status, int attempts) {}
}
