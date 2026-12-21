package com.chaekmeokja.highlight.domain;

import jakarta.persistence.LockModeType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface HighlightRepository extends JpaRepository<Highlight, Long> {

    /** 그 세션의 그 상태 문장, 만든 순서 */
    List<Highlight> findBySessionIdAndReviewStatusOrderByIdAsc(Long sessionId, String reviewStatus);

    /** 사용자의 이 상태인 첫 문장(내부 ID 순), 지운 것도 */
    Optional<Highlight> findFirstByUserIdAndReviewStatusOrderByIdAsc(Long userId, String reviewStatus);

    /** 그 세션의 그 상태 문장 중 지우지 않은 것, 만든 순서 */
    List<Highlight> findBySessionIdAndReviewStatusAndDeletedAtIsNullOrderByIdAsc(Long sessionId, String reviewStatus);

    /**
     * 목록 한 쪽(MY-01·02): 그 사용자의 {@code confirmed}이고 지우지 않은 문장, {@code created_at} 내림차순, 같으면 내부 ID 내림차순.
     * 책을 주면 그 책만. 무늬({@code \\}로 이스케이프한 LIKE)를 주면 보이는 글이 맞거나 책이 {@code patternBookIds} 안인 것만.
     * 커서가 있으면 그 항목(공개 ID) 뒤부터.
     *
     * @param patternBookIds 무늬가 없으면 쓰지 않는다. 비면 안 되므로 맞는 책이 없을 때는 없는 ID를 넣는다
     */
    @Query(value = """
			SELECT h.* FROM highlights h
			WHERE h.user_id = :userId AND h.review_status = 'confirmed' AND h.deleted_at IS NULL
			  AND (cast(:bookId AS bigint) IS NULL OR h.book_id = :bookId)
			  AND (cast(:pattern AS text) IS NULL
			       OR coalesce(h.edited_text, h.text) ILIKE cast(:pattern AS text) ESCAPE '\\'
			       OR h.book_id IN (:patternBookIds))
			  AND (cast(:afterId AS text) IS NULL
			       OR (h.created_at, h.id)
			          < (cast(:afterTime AS timestamptz), (SELECT c.id FROM highlights c WHERE c.public_id = :afterId)))
			ORDER BY h.created_at DESC, h.id DESC
			LIMIT :limit
			""", nativeQuery = true)
    List<Highlight> findPage(
            Long userId,
            Long bookId,
            String pattern,
            Collection<Long> patternBookIds,
            Instant afterTime,
            String afterId,
            int limit);

    /** {@link #findTarget}을 잠가 읽는다({@code FOR UPDATE}). 고치기가 겹치면 차례로 지나간다(V38) */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("""
			SELECT h FROM Highlight h WHERE h.publicId = :publicId AND h.userId = :userId
			  AND h.reviewStatus = 'confirmed' AND h.deletedAt IS NULL
			""")
    Optional<Highlight> findTargetForUpdate(String publicId, Long userId);

    /**
     * 고친 글과 방법을 쓴다. 보이는 글이 바뀌었으면 같은 UPDATE에서 {@code text_version}을 1 올린다(워커가 늦은 임베딩을 버리는 기준)
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
			UPDATE highlights SET edited_text = :editedText, edit_method = :editMethod,
			  text_version = text_version + (CASE WHEN :shownChanged THEN 1 ELSE 0 END), updated_at = :now
			WHERE id = :id
			""", nativeQuery = true)
    int writeEdit(long id, String editedText, String editMethod, boolean shownChanged, Instant now);

    /** 그 사용자의 내 문장 API 대상 하나({@code confirmed}이고 지우지 않은 것) */
    @Query("""
			SELECT h FROM Highlight h WHERE h.publicId = :publicId AND h.userId = :userId
			  AND h.reviewStatus = 'confirmed' AND h.deletedAt IS NULL
			""")
    Optional<Highlight> findTarget(String publicId, Long userId);

    /**
     * 연관 있는 문장(MY-04): 대상과 같은 사용자, {@code confirmed}이고 지우지 않은 다른 문장 중 임베딩 모델이 같은 것을 코사인 점수(소수
     * 둘째 자리 반올림) 내림차순, 같으면 내부 ID 내림차순으로. 대상 벡터는 SQL 안에서 읽는다. 대상에 임베딩이 없으면 빈 목록
     */
    @Query(value = """
			SELECT c.id AS id, round(cast(1 - (c.embedding <=> t.embedding) AS numeric), 2) AS score
			FROM highlights t
			JOIN highlights c ON c.user_id = t.user_id AND c.id <> t.id
			WHERE t.id = :targetId AND t.embedding IS NOT NULL
			  AND c.review_status = 'confirmed' AND c.deleted_at IS NULL
			  AND c.embedding IS NOT NULL AND c.embedding_model = t.embedding_model
			  AND round(cast(1 - (c.embedding <=> t.embedding) AS numeric), 2) >= :minScore
			ORDER BY score DESC, c.id DESC
			LIMIT :limit
			""", nativeQuery = true)
    List<SimilarRow> findSimilar(long targetId, double minScore, int limit);

    /** {@link #findSimilar}의 한 줄 */
    interface SimilarRow {

        Long getId();

        BigDecimal getScore();
    }

    /** 최근에 남긴 내 문장({@code confirmed}이고 지우지 않은 것), {@code created_at} 내림차순, 같으면 내부 ID 내림차순(LIB-01) */
    List<Highlight> findByUserIdAndReviewStatusAndDeletedAtIsNullOrderByCreatedAtDescIdDesc(
            Long userId, String reviewStatus, Limit limit);

    /** 책 내부 ID별 문장 수({@code confirmed}이고 지우지 않은 것). 문장이 없는 책은 빠진다 */
    @Query(value = """
			SELECT h.book_id AS key, count(*) AS n FROM highlights h
			WHERE h.user_id = :userId AND h.review_status = 'confirmed' AND h.deleted_at IS NULL
			  AND h.book_id IN (:bookIds)
			GROUP BY h.book_id
			""", nativeQuery = true)
    List<IdCount> countByBookIds(long userId, Collection<Long> bookIds);

    /** 세션 내부 ID별 문장 수. 규칙은 {@link #countByBookIds}와 같다 */
    @Query(value = """
			SELECT h.session_id AS key, count(*) AS n FROM highlights h
			WHERE h.user_id = :userId AND h.review_status = 'confirmed' AND h.deleted_at IS NULL
			  AND h.session_id IN (:sessionIds)
			GROUP BY h.session_id
			""", nativeQuery = true)
    List<IdCount> countBySessionIds(long userId, Collection<Long> sessionIds);

    /** 오늘의 복습 후보(P-RVW-03): {@code confirmed}이고 지우지 않았고 그 시각 전에 남긴 내 문장 */
    @Query(value = """
			SELECT h.id AS id, h.created_at AS createdAt FROM highlights h
			WHERE h.user_id = :userId AND h.review_status = 'confirmed' AND h.deleted_at IS NULL
			  AND h.created_at < :createdBefore
			""", nativeQuery = true)
    List<Candidate> reviewCandidates(long userId, Instant createdBefore);

    /** 복습 후보 한 줄 */
    interface Candidate {

        Long getId();

        Instant getCreatedAt();
    }

    /** 기간 안에 남긴 내 문장의 책·시각·울림(기록 탭). 세는 규칙은 {@link #countByBookIds}와 같다 */
    @Query(value = """
			SELECT h.book_id AS bookId, h.created_at AS createdAt, f.rating AS rating FROM highlights h
			LEFT JOIN highlight_feelings f ON f.highlight_id = h.id
			WHERE h.user_id = :userId AND h.review_status = 'confirmed' AND h.deleted_at IS NULL
			  AND h.created_at >= :from AND h.created_at < :to
			""", nativeQuery = true)
    List<Stamp> stamps(long userId, Instant from, Instant to);

    /** 기록 탭 한 줄 */
    interface Stamp {

        Long getBookId();

        Instant getCreatedAt();

        Integer getRating();
    }

    /** 내부 ID별 수 한 줄 */
    interface IdCount {

        Long getKey();

        Long getN();
    }

    /** 지운 시각을 쓴다(MY-05). 이미 지웠으면 그대로 두고 0을 돌려준다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = """
			UPDATE highlights SET deleted_at = :now, updated_at = :now
			WHERE id = :id AND deleted_at IS NULL
			""", nativeQuery = true)
    int markDeleted(long id, Instant now);

    /** 지운 것까지 포함한 그 사용자의 {@code confirmed} 문장 하나(MY-05 지우기의 대상, 지운 것은 다시 지워도 204) */
    Optional<Highlight> findByPublicIdAndUserIdAndReviewStatus(String publicId, Long userId, String reviewStatus);

    /**
     * 계정 완전 삭제(P-DATA-01) 때 그 계정에 남은 문장을 지운다. 문장은 사진을 지울 때 대개 함께 지워져 있다
     * ({@code image_id ON DELETE CASCADE}). 임베딩 작업은 함께 지워지고, 복습의 문장 칸은 비워진다
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM highlights WHERE user_id = :userId", nativeQuery = true)
    int deleteAllOfUser(long userId);

    /** 계정 완전 삭제(P-DATA-01) 때 그 계정의 AI 교정 횟수를 지운다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM ai_correction_usage WHERE user_id = :userId", nativeQuery = true)
    int deleteCorrectionUsageOfUser(long userId);
}
