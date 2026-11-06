package com.chaekmeokja.action.api;

import java.security.Principal;

import com.chaekmeokja.action.application.ActionChange;
import com.chaekmeokja.action.application.ActionPage;
import com.chaekmeokja.action.application.ActionService;
import com.chaekmeokja.action.application.ActionView;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.pagination.PageRequest;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/**
 * 저장한 해보기(MY-06·07·08, spec "GET /actions", "PATCH /actions/{actionId}"). 로그인이 필요하다.
 */
@RestController
class ActionController {

	private final ActionService actions;

	private final PolicyProperties policies;

	ActionController(ActionService actions, PolicyProperties policies) {
		this.actions = actions;
		this.policies = policies;
	}

	/** 목록 한 쪽 + {@code counts} */
	@GetMapping("/actions")
	ActionPage list(Principal principal, @RequestParam(required = false) String status,
			@RequestParam(required = false) String bookId, @RequestParam(required = false) String cursor,
			@RequestParam(required = false) String limit) {
		return actions.list(principal.getName(), status, bookId, PageRequest.of(cursor, limit, policies));
	}

	@GetMapping("/actions/{actionId}")
	ActionView detail(Principal principal, @PathVariable String actionId) {
		return actions.detail(principal.getName(), actionId);
	}

	/** 보낸 칸만 바꾼다. 빈 본문은 422 */
	@PatchMapping("/actions/{actionId}")
	ActionView change(Principal principal, @PathVariable String actionId,
			@RequestBody(required = false) ActionChange body) {
		return actions.change(principal.getName(), actionId, body);
	}

}
