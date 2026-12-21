package com.chaekmeokja.acceptance.reviewlookback;

import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 책 지우기(LIB-05) 뒤 사진에서 나온 행이 함께 지워졌는지 DB에서 직접 본다. 지운 뒤에는 사진·세션 행이 없어 공개 ID로 잇는 조회로는 "없음"을 가릴 수 없으므로, 지우기 전에 사진의 내부 ID를
 * 받아 두고 그 ID로 센다. 세 표 모두 읽는 API가 없다.
 */
final class ReviewDeleteRows {

    private final JdbcTemplate jdbc;

    ReviewDeleteRows(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 이 사진(ph_…)의 내부 ID({@code page_images.id}). 지우기 전에 받아 둔다 */
    long imageId(String photoPublicId) {
        return jdbc.queryForObject("SELECT id FROM page_images WHERE public_id = ?", Long.class, photoPublicId);
    }

    /** 이 사진 내부 ID의 {@code page_sentences} 행 수 */
    long sentences(long imageId) {
        return jdbc.queryForObject("SELECT count(*) FROM page_sentences WHERE image_id = ?", Long.class, imageId);
    }

    /** 이 사진 내부 ID의 {@code review_drafts} 행 수 */
    long drafts(long imageId) {
        return jdbc.queryForObject("SELECT count(*) FROM review_drafts WHERE image_id = ?", Long.class, imageId);
    }

    /** 이 사진 내부 ID의 {@code highlights} 행 수 */
    long highlights(long imageId) {
        return jdbc.queryForObject("SELECT count(*) FROM highlights WHERE image_id = ?", Long.class, imageId);
    }
}
