package com.chaekmeokja.acceptance.support;

import java.sql.Timestamp;
import java.sql.Types;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * 워커가 쓰는 분석 결과를 워커처럼 DB에 쓴다( 머리말, "데이터"의
 * {@code page_sentences}). 실제 분석 워커(OCR, 표시 판별, LLM 추천)는 서버 밖에 있어 API로 만들 수 없기 때문이다.
 * <p>
 * 사진은 앱처럼 API로 등록한 뒤, 이 도우미로 {@code page_sentences} 행과 {@code page_images.status}만 쓴다.
 * 사진 상태는 워커가 쓰는 값 그대로다({@code processing}·{@code ready}·{@code low_ocr}·{@code failed}).
 * <p>
 * "표준 사진"({@link #standardPhoto}): 문장 10개(0~9), 1·2번 형광펜 묶음({@code opencv}), 6번 밑줄 묶음({@code llm}),
 * {@code llm_rank} 1=2번, 2=5번, 3=8번, 4=9번인 {@code ready} 사진. 문장 글은 {@link #text(int)}다.
 */
public final class WorkerResults {

    /** 표준 사진의 형광펜 묶음(1·2번) */
    public static final int STANDARD_HIGHLIGHTER_GROUP = 1;

    /** 표준 사진의 밑줄 묶음(6번) */
    public static final int STANDARD_UNDERLINE_GROUP = 2;

    private final JdbcTemplate jdbc;

    public WorkerResults(DataSource dataSource) {
        this.jdbc = new JdbcTemplate(dataSource);
    }

    /** 페이지 문장 {@code idx}번의 OCR 글. 문장마다 달라 이어 붙인 글을 그대로 비교할 수 있다 */
    public static String text(int idx) {
        return "페이지의 " + idx + "번 문장입니다.";
    }

    /** 표준 사진의 문장 10개 */
    public static List<Sentence> standardSentences() {
        List<Sentence> sentences = new ArrayList<>();
        for (int idx = 0; idx < 10; idx++) {
            sentences.add(Sentence.plain(idx));
        }
        sentences.set(1, Sentence.plain(1).marked("highlighter", STANDARD_HIGHLIGHTER_GROUP, "opencv"));
        sentences.set(
                2,
                Sentence.plain(2)
                        .marked("highlighter", STANDARD_HIGHLIGHTER_GROUP, "opencv")
                        .ranked(1));
        sentences.set(5, Sentence.plain(5).ranked(2));
        sentences.set(6, Sentence.plain(6).marked("underline", STANDARD_UNDERLINE_GROUP, "llm"));
        sentences.set(8, Sentence.plain(8).ranked(3));
        sentences.set(9, Sentence.plain(9).ranked(4));
        return sentences;
    }

    /** 이 사진(ph_…)을 표준 사진으로: 표준 문장 10개를 쓰고 {@code ready}로 바꾼다 */
    public void standardPhoto(String photoPublicId) {
        finish(photoPublicId, "ready", standardSentences());
    }

    /** 워커가 분석을 마친 것처럼 문장을 쓰고 사진 상태를 바꾼다 */
    public void finish(String photoPublicId, String status, List<Sentence> sentences) {
        writeSentences(photoPublicId, sentences);
        status(photoPublicId, status);
    }

    /** 이 사진(ph_…)의 {@code page_sentences} 행을 쓴다. {@code bbox}·{@code llm_prompt_version}은 비운다 */
    public void writeSentences(String photoPublicId, List<Sentence> sentences) {
        long imageId = jdbc.queryForObject("SELECT id FROM page_images WHERE public_id = ?", Long.class, photoPublicId);
        Timestamp now = Timestamp.from(TestClock.shared().now());
        for (Sentence s : sentences) {
            // 숫자 칸은 타입을 정하지 않고 보내 칸의 타입(int·text 어느 쪽이든)으로 맞춘다
            jdbc.update("""
					INSERT INTO page_sentences
					    (image_id, idx, raw_text, llm_rank, mark_type, mark_group, mark_detected_by, created_at)
					VALUES (?, ?, ?, ?, ?, ?, ?, ?)
					""", ps -> {
                ps.setLong(1, imageId);
                ps.setInt(2, s.idx());
                ps.setString(3, s.rawText());
                setUntyped(ps, 4, s.llmRank());
                ps.setString(5, s.markType());
                setUntyped(ps, 6, s.markGroup());
                ps.setString(7, s.markDetectedBy());
                ps.setTimestamp(8, now);
            });
        }
    }

    /** 이 사진(ph_…)의 {@code page_images.status}를 바꾼다(워커가 가져가면 {@code processing}, 끝나면 결과 상태) */
    public void status(String photoPublicId, String status) {
        int updated = jdbc.update(
                "UPDATE page_images SET status = ?, updated_at = ? WHERE public_id = ?",
                status,
                Timestamp.from(TestClock.shared().now()),
                photoPublicId);
        if (updated != 1) {
            throw new IllegalStateException("사진 행이 없다: " + photoPublicId);
        }
    }

    private static void setUntyped(java.sql.PreparedStatement ps, int index, Integer value)
            throws java.sql.SQLException {
        if (value == null) {
            ps.setNull(index, Types.NULL);
        } else {
            ps.setObject(index, value.toString(), Types.OTHER);
        }
    }

    /**
     * {@code page_sentences} 한 줄. 표시가 없으면 {@code markType}·{@code markGroup}·{@code markDetectedBy}가 모두 null,
     * 추천 순위가 없으면 {@code llmRank}가 null이다.
     */
    public record Sentence(
            int idx, String rawText, Integer llmRank, String markType, Integer markGroup, String markDetectedBy) {

        /** 표시도 순위도 없는 문장. 글은 {@link WorkerResults#text(int)} */
        public static Sentence plain(int idx) {
            return new Sentence(idx, text(idx), null, null, null, null);
        }

        /** 이 문장에 표시를 더한 것 */
        public Sentence marked(String type, int group, String detectedBy) {
            return new Sentence(idx, rawText, llmRank, type, group, detectedBy);
        }

        /** 이 문장에 추천 순위를 더한 것 */
        public Sentence ranked(int rank) {
            return new Sentence(idx, rawText, rank, markType, markGroup, markDetectedBy);
        }
    }
}
