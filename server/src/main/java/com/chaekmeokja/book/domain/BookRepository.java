package com.chaekmeokja.book.domain;

import java.time.Instant;
import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 책은 없는 책과 같다(404).
 */
public interface BookRepository extends JpaRepository<Book, Long> {

	Optional<Book> findByPublicIdAndUserId(String publicId, Long userId);

	long countByUserIdAndStatus(Long userId, BookStatus status);

	Optional<Book> findByUserIdAndTitleKeyAndAuthorKey(Long userId, String titleKey, String authorKey);

	/**
	 * 목록 첫 페이지. 순서는 {@code coalesce(last_read_at, created_at)} 내림차순, 같으면 {@code public_id} 바이트 순서
	 * 내림차순(인덱스 {@code ix_books_user_list}).
	 *
	 * @param status {@code reading}·{@code finished}, {@code null}이면 둘 다
	 */
	@Query(value = """
			SELECT * FROM books
			WHERE user_id = :userId AND (cast(:status AS text) IS NULL OR status = :status)
			ORDER BY coalesce(last_read_at, created_at) DESC, public_id COLLATE "C" DESC
			LIMIT :limit
			""", nativeQuery = true)
	List<Book> findPage(Long userId, String status, int limit);

	/** {@link #findPage}의 다음 페이지: (정렬 시각, public_id)가 커서보다 뒤인 책 */
	@Query(value = """
			SELECT * FROM books
			WHERE user_id = :userId AND (cast(:status AS text) IS NULL OR status = :status)
			  AND (coalesce(last_read_at, created_at), public_id COLLATE "C") < (:afterTime, :afterId)
			ORDER BY coalesce(last_read_at, created_at) DESC, public_id COLLATE "C" DESC
			LIMIT :limit
			""", nativeQuery = true)
	List<Book> findPageAfter(Long userId, String status, Instant afterTime, String afterId, int limit);

	/**
	 * 같은 책(유일 인덱스 {@code (user_id, title_key, author_key)})이 없을 때만 넣는다. 넣었으면 1, 이미 있으면 0.
	 * 같은 책을 넣는 다른 트랜잭션이 아직 끝나지 않았으면 그 결과를 기다리므로, 동시에 와도 한 요청만 1을 받는다.
	 */
	@Modifying
	@Query(value = """
			INSERT INTO books (public_id, user_id, title, author, title_key, author_key, status, created_at, updated_at)
			VALUES (:publicId, :userId, :title, :author, :titleKey, :authorKey, 'reading', :now, :now)
			ON CONFLICT (user_id, title_key, author_key) DO NOTHING
			""", nativeQuery = true)
	int insertIfAbsent(String publicId, Long userId, String title, String author, String titleKey, String authorKey,
			Instant now);

}
