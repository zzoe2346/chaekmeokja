package com.chaekmeokja.action.application;

import java.util.List;

import com.fasterxml.jackson.annotation.JsonInclude;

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
	public record Suggestion(String suggestionId, String content, List<Source> sources, String result) {
	}

	public record Source(String highlightId, String text, String bookTitle, Integer page) {
	}

}
