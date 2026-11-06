package com.chaekmeokja.reminder.domain;

import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface DailyReviewRepository extends JpaRepository<DailyReview, Long> {

	/**
	 * 그날 행이 없을 때만 만든다. 한 문장(INSERT … ON CONFLICT DO NOTHING)이라 작업과 {@code GET /library}가 겹쳐도 행은 하나이고,
	 * 진 쪽은 아무것도 하지 않는다. 그 뒤 {@link #findByUserIdAndReviewDate}로 다시 읽는다.
	 */
	@Modifying(flushAutomatically = true, clearAutomatically = true)
	@Query(value = """
			insert into reviews (public_id, user_id, highlight_id, review_date, created_at, updated_at)
			values (:publicId, :userId, :highlightId, :reviewDate, :now, :now)
			on conflict (user_id, review_date) do nothing
			""", nativeQuery = true)
	int insertIfAbsent(String publicId, long userId, Long highlightId, LocalDate reviewDate, Instant now);

	Optional<DailyReview> findByUserIdAndReviewDate(Long userId, LocalDate reviewDate);

	/** 그 사용자의 문장별 마지막으로 뽑힌 날. 고를 때 쓴다(P-RVW-03) */
	@Query(value = """
			select highlight_id as highlightId, max(review_date) as lastDate from reviews
			where user_id = :userId and highlight_id is not null
			group by highlight_id
			""", nativeQuery = true)
	List<LastPicked> lastPicked(long userId);

	interface LastPicked {

		Long getHighlightId();

		LocalDate getLastDate();

	}

}
