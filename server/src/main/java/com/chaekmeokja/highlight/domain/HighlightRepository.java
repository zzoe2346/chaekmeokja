package com.chaekmeokja.highlight.domain;

import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;

import jakarta.persistence.LockModeType;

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
	List<Highlight> findPage(Long userId, Long bookId, String pattern, Collection<Long> patternBookIds,
			Instant afterTime, String afterId, int limit);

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

	/** 그 사용자의 내 문장 API 대상 하나({@code confirmed}이고 지우지 않은 것, spec "대상 문장") */
	@Query("""
			SELECT h FROM Highlight h WHERE h.publicId = :publicId AND h.userId = :userId
			  AND h.reviewStatus = 'confirmed' AND h.deletedAt IS NULL
			""")
	Optional<Highlight> findTarget(String publicId, Long userId);

}
