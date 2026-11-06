package com.chaekmeokja.action.api;

import java.security.Principal;
import java.util.List;

import com.chaekmeokja.action.application.AcceptedSuggestion;
import com.chaekmeokja.action.application.ActionFinishService;
import com.chaekmeokja.action.application.ActionSuggestionService;
import com.chaekmeokja.action.application.FinishView;
import com.chaekmeokja.action.application.SessionSummary;
import com.chaekmeokja.action.application.SessionSummaryService;
import com.chaekmeokja.action.application.SuggestionsView;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 해보기 제안(docs/work/2026-11-05-action-suggest/spec.md). 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의
 * sub(us_…)다.
 */
@RestController
class ActionSuggestionController {

	private final ActionSuggestionService suggestions;

	private final ActionFinishService finishes;

	private final SessionSummaryService summaries;

	ActionSuggestionController(ActionSuggestionService suggestions, ActionFinishService finishes,
			SessionSummaryService summaries) {
		this.suggestions = suggestions;
		this.finishes = finishes;
		this.summaries = summaries;
	}

	/** ACT-01·04·07. 200 + 제안(이미 있으면 그대로) */
	@PostMapping("/sessions/{sessionId}/action-suggestions")
	SuggestionsView suggest(Principal principal, @PathVariable String sessionId) {
		return suggestions.suggest(principal.getName(), sessionId);
	}

	/** ACT-02, P-ACT-02. 200 + 남긴 것과 새 제안 */
	@PostMapping("/sessions/{sessionId}/action-suggestions/regenerate")
	SuggestionsView regenerate(Principal principal, @PathVariable String sessionId,
			@RequestBody RegenerateRequest body) {
		return suggestions.regenerate(principal.getName(), sessionId, body.keepIds());
	}

	/** ACT-02·03. 201 + 저장한 해보기(넘기면 빈 목록). {@code Idempotency-Key} 필수 */
	@PostMapping("/sessions/{sessionId}/action-suggestions/finish")
	@ResponseStatus(HttpStatus.CREATED)
	FinishView finish(Principal principal, @PathVariable String sessionId,
			@RequestHeader(name = "Idempotency-Key", required = false) String idempotencyKey,
			@RequestBody FinishRequest body) {
		return finishes.finish(principal.getName(), sessionId, idempotencyKey, body.accept());
	}

	/** ACT-05·06. 200 + 오늘의 독서 요약 */
	@GetMapping("/sessions/{sessionId}/summary")
	SessionSummary summary(Principal principal, @PathVariable String sessionId) {
		return summaries.summary(principal.getName(), sessionId);
	}

	/** finish 본문. {@code accept}가 없으면 422(서비스가 본다) */
	record FinishRequest(List<AcceptedSuggestion> accept) {
	}

	/** 다시 제안 본문. {@code keepIds}가 없으면 422(서비스가 본다) */
	record RegenerateRequest(List<String> keepIds) {
	}

}
