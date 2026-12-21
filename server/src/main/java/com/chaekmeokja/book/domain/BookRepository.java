package com.chaekmeokja.book.domain;

import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * 찾는 메서드는 모두 사용자 ID를 함께 받는다. 남의 책은 없는 책과 같다(404).
 */
public interface BookRepository extends JpaRepository<Book, Long> {

    Optional<Book> findByPublicIdAndUserId(String publicId, Long userId);

    /**
     * 행을 잠그고({@code SELECT … FOR UPDATE}) 읽는다. 같은 책을 고치는 요청이 줄을 서서, 서로 다른 칸을 바꾼 동시 요청이
     * 서로의 쓰기를 덮지 않는다(엔티티는 모든 칸을 한꺼번에 UPDATE한다). 트랜잭션 안에서 부른다.
     */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select b from Book b where b.publicId = :publicId and b.userId = :userId")
    Optional<Book> findOwnedForUpdate(String publicId, Long userId);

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
			INSERT INTO books (public_id, user_id, title, author, title_key, author_key, status, cover_url, isbn, publisher,
			                   created_at, updated_at)
			VALUES (:publicId, :userId, :title, :author, :titleKey, :authorKey, 'reading', :coverUrl, :isbn, :publisher,
			        :now, :now)
			ON CONFLICT (user_id, title_key, author_key) DO NOTHING
			""", nativeQuery = true)
    int insertIfAbsent(
            String publicId,
            Long userId,
            String title,
            String author,
            String titleKey,
            String authorKey,
            String coverUrl,
            String isbn,
            String publisher,
            Instant now);

    /** 제목이나 저자가 이 LIKE 무늬({@code \\}로 이스케이프한 것)에 맞는 그 사용자의 책 ID */
    @Query(value = """
			SELECT b.id FROM books b WHERE b.user_id = :userId
			  AND (b.title ILIKE :pattern ESCAPE '\\' OR b.author ILIKE :pattern ESCAPE '\\')
			""", nativeQuery = true)
    List<Long> findIdsMatching(Long userId, String pattern);

    /** 그 사용자의 이 공개 ID들의 책 */
    List<Book> findByUserIdAndPublicIdIn(Long userId, Collection<String> publicIds);

    /** 그 사용자의 책을 모두 잠가 읽는다(계정 완전 삭제, P-DATA-01). 트랜잭션 안에서 부른다 */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select b from Book b where b.userId = :userId order by b.id")
    List<Book> findAllOwnedForUpdate(Long userId);
}
