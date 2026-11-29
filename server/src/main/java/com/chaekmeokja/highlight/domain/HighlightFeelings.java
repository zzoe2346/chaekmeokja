package com.chaekmeokja.highlight.domain;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Arrays;
import java.util.List;
import java.util.Optional;

import org.jspecify.annotations.Nullable;
import org.springframework.jdbc.core.simple.JdbcClient;
import org.springframework.stereotype.Repository;

/**
 * 문장 감상({@code highlight_feelings}, SEO-206). 문장 하나에 한 행.
 * <p>
 * 감정 키는 쉼표로 이어 {@code text[]}로 바꿔 쓴다. 키는 서비스가 정해진 목록으로 검사해 쉼표가 들어오지 않는다.
 */
@Repository
public class HighlightFeelings {

	private final JdbcClient jdbc;

	HighlightFeelings(JdbcClient jdbc) {
		this.jdbc = jdbc;
	}

	/** 저장한 감상 한 행 */
	public record Row(@Nullable Integer rating, List<String> emotions, String memo, Instant updatedAt) {
	}

	/** 이 문장의 감상 */
	public Optional<Row> find(long highlightId) {
		return jdbc.sql("""
				SELECT rating, array_to_string(emotions, ',') AS emotions, memo, updated_at
				FROM highlight_feelings WHERE highlight_id = :highlightId
				""")
			.param("highlightId", highlightId)
			.query((rs, n) -> {
				int rating = rs.getInt("rating");
				Integer ratingOrNull = rs.wasNull() ? null : rating;
				String joined = rs.getString("emotions");
				List<String> emotions = joined.isEmpty() ? List.of() : Arrays.asList(joined.split(","));
				return new Row(ratingOrNull, emotions, rs.getString("memo"), rs.getTimestamp("updated_at").toInstant());
			})
			.optional();
	}

	/** 넣거나 덮어쓴다. 같은 문장에 동시에 와도 행은 하나다(기본 키 {@code highlight_id}) */
	public void upsert(long highlightId, long userId, @Nullable Integer rating, List<String> emotions, String memo,
			Instant now) {
		jdbc.sql("""
				INSERT INTO highlight_feelings (highlight_id, user_id, rating, emotions, memo, created_at, updated_at)
				VALUES (:highlightId, :userId, :rating, string_to_array(:emotions, ','), :memo, :now, :now)
				ON CONFLICT (highlight_id) DO UPDATE
				  SET rating = EXCLUDED.rating, emotions = EXCLUDED.emotions, memo = EXCLUDED.memo,
				      updated_at = EXCLUDED.updated_at
				""")
			.param("highlightId", highlightId)
			.param("userId", userId)
			.param("rating", rating, java.sql.Types.SMALLINT)
			.param("emotions", String.join(",", emotions))
			.param("memo", memo)
			.param("now", Timestamp.from(now))
			.update();
	}

	/** 이 문장의 감상을 지운다. 없으면 아무것도 하지 않는다 */
	public void delete(long highlightId) {
		jdbc.sql("DELETE FROM highlight_feelings WHERE highlight_id = :highlightId")
			.param("highlightId", highlightId)
			.update();
	}

	/** 계정을 완전히 지울 때(P-DATA-01) */
	public int deleteAllOfUser(long userId) {
		return jdbc.sql("DELETE FROM highlight_feelings WHERE user_id = :userId").param("userId", userId).update();
	}

}
