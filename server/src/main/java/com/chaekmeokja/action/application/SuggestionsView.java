package com.chaekmeokja.action.application;

import java.util.List;

import com.chaekmeokja.highlight.HighlightRef;
import com.fasterxml.jackson.annotation.JsonInclude;

import org.jspecify.annotations.Nullable;

/**
 * {@code POST /sessions/{id}/action-suggestions}의 응답(ACT-01·07).
 *
 * @param status {@code proposed}(고르는 중) 또는 {@code finished}(마침)
 * @param regenerationsLeft 남은 다시 제안 횟수
 */
public record SuggestionsView(String status, List<Suggestion> suggestions, int regenerationsLeft) {

	/**
	 * @param result 마친 세션에서만 그 제안의 상태({@code todo}·{@code done}·{@code dismissed})
	 */
	@JsonInclude(JsonInclude.Include.NON_NULL)
	public record Suggestion(String suggestionId, String content, List<Source> sources, @Nullable String result) {
	}

	/**
	 * 출처 줄. 지운 문장(MY-05)이면 {@code highlightId}·{@code text}가 {@code null}이고 책 제목·쪽수는 남는다.
	 */
	public record Source(@Nullable String highlightId, @Nullable String text, String bookTitle, @Nullable Integer page, boolean deleted) {

		static Source of(HighlightRef ref, String bookTitle) {
			return ref.deleted() ? new Source(null, null, bookTitle, ref.page(), true)
					: new Source(ref.publicId(), ref.text(), bookTitle, ref.page(), false);
		}

	}

}
