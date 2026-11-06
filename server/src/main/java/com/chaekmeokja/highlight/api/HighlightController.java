package com.chaekmeokja.highlight.api;

import java.security.Principal;
import java.util.List;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.pagination.CursorPage;
import com.chaekmeokja.common.pagination.PageRequest;
import com.chaekmeokja.highlight.application.AiCorrection;
import com.chaekmeokja.highlight.application.AiCorrectionService;
import com.chaekmeokja.highlight.application.HighlightDeleteService;
import com.chaekmeokja.highlight.application.HighlightDetail;
import com.chaekmeokja.highlight.application.HighlightEditService;
import com.chaekmeokja.highlight.application.HighlightItem;
import com.chaekmeokja.highlight.application.HighlightQueryService;
import com.chaekmeokja.highlight.application.SimilarHighlight;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

import tools.jackson.databind.JsonNode;

/**
 * 내 문장(MY-01~05, docs/work/2026-11-05-highlight-my-sentences/spec.md). 로그인이 필요하다.
 */
@RestController
class HighlightController {

	private final HighlightQueryService queries;

	private final PolicyProperties policies;

	private final HighlightEditService edits;

	private final HighlightDeleteService deletes;

	private final AiCorrectionService corrections;

	HighlightController(HighlightQueryService queries, HighlightEditService edits, HighlightDeleteService deletes,
			AiCorrectionService corrections, PolicyProperties policies) {
		this.corrections = corrections;
		this.deletes = deletes;
		this.queries = queries;
		this.edits = edits;
		this.policies = policies;
	}

	/** 목록·검색 한 쪽 */
	@GetMapping("/highlights")
	CursorPage<HighlightItem> list(Principal principal, @RequestParam(required = false) String bookId,
			@RequestParam(required = false) String q, @RequestParam(required = false) String cursor,
			@RequestParam(required = false) String limit) {
		return queries.list(principal.getName(), bookId, q, PageRequest.of(cursor, limit, policies));
	}

	/** 고치기. 200 + 상세 */
	@PatchMapping("/highlights/{highlightId}")
	HighlightDetail edit(Principal principal, @PathVariable String highlightId,
			@RequestBody(required = false) JsonNode body) {
		return edits.edit(principal.getName(), highlightId, body);
	}

	/** 상세. 남의 것·없는 것·dismissed·지운 것은 404 */
	@GetMapping("/highlights/{highlightId}")
	HighlightDetail detail(Principal principal, @PathVariable String highlightId) {
		return queries.detail(principal.getName(), highlightId);
	}

	/** 연관 있는 문장. 대상이 없으면 404 */
	@GetMapping("/highlights/{highlightId}/similar")
	SimilarResponse similar(Principal principal, @PathVariable String highlightId) {
		return new SimilarResponse(queries.similar(principal.getName(), highlightId));
	}

	record SimilarResponse(List<SimilarHighlight> items) {
	}

	/** 지우기. 204. 이미 지웠어도 204 */
	@DeleteMapping("/highlights/{highlightId}")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void delete(Principal principal, @PathVariable String highlightId) {
		deletes.delete(principal.getName(), highlightId);
	}

	/** AI로 고치기 미리 보기. 저장하지 않는다. 하루 한도면 429, LLM이 안 되면 503 */
	@PostMapping("/highlights/{highlightId}/ai-correction")
	AiCorrection aiCorrection(Principal principal, @PathVariable String highlightId) {
		return corrections.correct(principal.getName(), highlightId);
	}

}
