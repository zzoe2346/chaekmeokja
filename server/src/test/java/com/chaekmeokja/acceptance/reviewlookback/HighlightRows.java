package com.chaekmeokja.acceptance.reviewlookback;

import java.sql.Timestamp;
import java.util.Comparator;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 완료가 만든 {@code highlights} 행과 세션 행을 DB에서 직접 본다. {@code dismissed} 행과 {@code mark_type}·{@code detected_by}는 읽는 API가 없고(내 문장 API는
 * highlights 폴더 몫), {@code review_completed_at}은 세션 응답에 내보내지 않기 때문이다.
 */
final class HighlightRows {

    private final JdbcTemplate jdbc;

    HighlightRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /**
     * {@code highlights} 한 줄.
     *
     * @param start 직접 입력이면 null
     * @param end 직접 입력이면 null
     */
    record Row(
            String photoId,
            Integer start,
            Integer end,
            int sentenceCount,
            String text,
            String markType,
            String detectedBy,
            String reviewStatus,
            String publicId) {

        /** {@code "confirmed [1~2] highlighter opencv"} 모양. 범위가 없으면 {@code [-]} */
        String summary() {
            String range = start == null ? "[-]" : "[" + start + "~" + end + "]";
            return reviewStatus + " " + range + " " + markType + " " + detectedBy;
        }
    }

    /** 이 사진(ph_…)의 {@code highlights} 행들 */
    List<Row> ofPhoto(String photoPublicId) {
        return jdbc.query(
                """
				SELECT p.public_id AS photo_id, h.sentence_start_idx, h.sentence_end_idx, h.sentence_count, h.text,
				       h.mark_type, h.detected_by, h.review_status, h.public_id
				FROM highlights h JOIN page_images p ON p.id = h.image_id
				WHERE p.public_id = ?
				ORDER BY h.id
				""",
                (rs, i) -> new Row(
                        rs.getString("photo_id"),
                        (Integer) rs.getObject("sentence_start_idx"),
                        (Integer) rs.getObject("sentence_end_idx"),
                        rs.getInt("sentence_count"),
                        rs.getString("text"),
                        rs.getString("mark_type"),
                        rs.getString("detected_by"),
                        rs.getString("review_status"),
                        rs.getString("public_id")),
                photoPublicId);
    }

    /** 이 사진(ph_…)의 행들의 {@link Row#summary()} */
    List<String> summaries(String photoPublicId) {
        return ofPhoto(photoPublicId).stream().map(Row::summary).toList();
    }

    /** 이 사진(ph_…)의 행 가운데 이 상태({@code confirmed}·{@code dismissed})인 것 */
    List<Row> ofPhoto(String photoPublicId, String reviewStatus) {
        return ofPhoto(photoPublicId).stream()
                .filter(r -> r.reviewStatus().equals(reviewStatus))
                .toList();
    }

    /** 이 사진(ph_…)의 {@code confirmed} 행 범위를 {@code [start, end]} 목록으로, {@code start} 순(직접 입력은 뺀다) */
    List<List<Integer>> confirmedRanges(String photoPublicId) {
        return ofPhoto(photoPublicId, "confirmed").stream()
                .filter(r -> r.start() != null)
                .sorted(Comparator.comparing(Row::start))
                .map(r -> List.of(r.start(), r.end()))
                .toList();
    }

    /** 이 세션(se_…)의 {@code highlights} 행 수 */
    long countOfSession(String sessionPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM highlights h JOIN reading_sessions s ON s.id = h.session_id WHERE s.public_id = ?
				""", Long.class, sessionPublicId);
    }

    /** 이 사진(ph_…)의 {@code highlights} 행 수 */
    long countOfPhoto(String photoPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM highlights h JOIN page_images p ON p.id = h.image_id WHERE p.public_id = ?
				""", Long.class, photoPublicId);
    }

    /** 이 세션(se_…)의 {@code status} */
    String sessionStatus(String sessionPublicId) {
        return jdbc.queryForObject(
                "SELECT status FROM reading_sessions WHERE public_id = ?", String.class, sessionPublicId);
    }

    /** 이 세션(se_…)의 {@code review_completed_at}. 없으면 null */
    Timestamp reviewCompletedAt(String sessionPublicId) {
        return jdbc.queryForObject(
                "SELECT review_completed_at FROM reading_sessions WHERE public_id = ?",
                Timestamp.class,
                sessionPublicId);
    }
}
