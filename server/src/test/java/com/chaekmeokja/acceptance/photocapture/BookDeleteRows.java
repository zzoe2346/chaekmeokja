package com.chaekmeokja.acceptance.photocapture;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 책 지우기(LIB-05)와 파일 지우기의 결과를 DB에서 직접 본다. 사진·작업 행과 {@code storage_deletions}는 읽는 API가 없고,
 * 지운 뒤에는 세션도 없어 세션으로 잇는 조회({@link PhotoRows#countOfSession})로는 "없음"을 가릴 수 없어 ID로 본다.
 * <p>
 * "없는 키 줄"은 API로 만들 수 없어(서버는 있던 사진의 키만 넣는다) {@link #insertDeletion}으로 직접 넣는다.
 */
final class BookDeleteRows {

    private final JdbcTemplate jdbc;

    BookDeleteRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사진(ph_…) 행이 있는지 */
    boolean photoExists(String photoPublicId) {
        return jdbc.queryForObject("SELECT count(*) FROM page_images WHERE public_id = ?", Long.class, photoPublicId)
                > 0;
    }

    /** 이 사진(ph_…)의 작업 행 ID들. 사진 행이 지워진 뒤에도 작업 행이 남았는지 보려고 미리 받아 둔다 */
    List<Long> jobIdsOfPhoto(String photoPublicId) {
        return jdbc.queryForList("""
				SELECT j.id FROM processing_jobs j JOIN page_images p ON p.id = j.image_id WHERE p.public_id = ?
				""", Long.class, photoPublicId);
    }

    /** 이 ID들 가운데 아직 있는 작업 행 수 */
    long jobCount(List<Long> jobIds) {
        long count = 0;
        for (Long id : jobIds) {
            count += jdbc.queryForObject("SELECT count(*) FROM processing_jobs WHERE id = ?", Long.class, id);
        }
        return count;
    }

    /** {@code storage_deletions}에 이 키가 있는 줄 수 */
    long deletionsOf(String storageKey) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM storage_deletions WHERE storage_key = ?", Long.class, storageKey);
    }

    /** {@code storage_deletions}에 이 키의 줄을 직접 넣는다(저장소에 없는 키 줄을 만들 때) */
    void insertDeletion(String storageKey) {
        jdbc.update(
                "INSERT INTO storage_deletions (storage_key, attempts, last_error, created_at) VALUES (?, 0, NULL, now())",
                storageKey);
    }
}
