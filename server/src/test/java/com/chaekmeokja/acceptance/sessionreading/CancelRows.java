package com.chaekmeokja.acceptance.sessionreading;

import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 세션 취소 뒤 사진·작업 행과 {@code storage_deletions}를 DB에서 직접 본다. 셋 다 읽는 API가 없고, 취소 뒤에는 세션도 없어
 * 세션으로 잇는 조회로는 "없음"을 가릴 수 없어 사진 ID·작업 ID·사용자로 본다.
 * <p>
 * 워커가 작업을 가져간 상태({@code processing})는 API로 만들 수 없어(가져가기는 워커) {@link #claimJobs}로 직접 바꾼다.
 */
final class CancelRows {

    private final JdbcTemplate jdbc;

    CancelRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사진(ph_…) 행이 있는지 */
    boolean photoExists(String photoPublicId) {
        return jdbc.queryForObject("SELECT count(*) FROM page_images WHERE public_id = ?", Long.class, photoPublicId)
                > 0;
    }

    /** 이 사진(ph_…) 행의 {@code status} */
    String photoStatus(String photoPublicId) {
        return jdbc.queryForObject("SELECT status FROM page_images WHERE public_id = ?", String.class, photoPublicId);
    }

    /** 이 사용자(us_…)의 사진 행 수(상태와 상관없이) */
    long photoCountOfUser(String userPublicId) {
        return jdbc.queryForObject("""
				SELECT count(*) FROM page_images p JOIN users u ON u.id = p.user_id WHERE u.public_id = ?
				""", Long.class, userPublicId);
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

    /** 이 사진(ph_…)의 작업과 사진을 워커가 가져간 것처럼 {@code processing}으로 바꾼다 */
    void claimJobs(String photoPublicId) {
        int jobs = jdbc.update("""
				UPDATE processing_jobs SET status = 'processing', attempts = attempts + 1,
				    locked_until = now() + interval '10 minutes'
				WHERE image_id = (SELECT id FROM page_images WHERE public_id = ?)
				""", photoPublicId);
        if (jobs != 1) {
            throw new IllegalStateException("작업 행이 하나가 아니다: " + jobs);
        }
        jdbc.update("UPDATE page_images SET status = 'processing' WHERE public_id = ?", photoPublicId);
    }

    /** 이 사진 내부 ID({@link #imageIdOf})의 {@code page_sentences} 행 수. 사진 행이 지워진 뒤에도 보려고 내부 ID로 본다 */
    long sentenceCountOfImage(long imageId) {
        return jdbc.queryForObject("SELECT count(*) FROM page_sentences WHERE image_id = ?", Long.class, imageId);
    }

    /** 이 사진(ph_…)의 내부 ID. 지워진 뒤 문장 행을 보려고 미리 받아 둔다 */
    long imageIdOf(String photoPublicId) {
        return jdbc.queryForObject("SELECT id FROM page_images WHERE public_id = ?", Long.class, photoPublicId);
    }

    /** {@code storage_deletions}에 이 키가 있는 줄 수 */
    long deletionsOf(String storageKey) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM storage_deletions WHERE storage_key = ?", Long.class, storageKey);
    }
}
