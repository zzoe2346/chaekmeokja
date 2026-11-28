package com.chaekmeokja.session.api;

import java.security.Principal;

import com.chaekmeokja.session.application.SessionService;

import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 독서 세션. 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
@RequestMapping("/sessions")
class SessionController {

	private final SessionService sessionService;

	SessionController(SessionService sessionService) {
		this.sessionService = sessionService;
	}

	/** SES-01. 201 + 세션 한 개 */
	@PostMapping
	@ResponseStatus(HttpStatus.CREATED)
	SessionResponse start(Principal principal, @RequestBody StartSessionRequest request) {
		return SessionResponse.from(sessionService.start(principal.getName(), request.bookId()));
	}

	/** SES-02 */
	@GetMapping("/{sessionId}")
	SessionResponse get(Principal principal, @PathVariable String sessionId) {
		return SessionResponse.from(sessionService.get(principal.getName(), sessionId));
	}

	/** SES-03. 이미 끝난 세션이면 지금 값을 그대로 준다 */
	@PostMapping("/{sessionId}/end")
	SessionResponse end(Principal principal, @PathVariable String sessionId,
			@RequestBody(required = false) EndSessionRequest request) {
		return SessionResponse.from(
				sessionService.end(principal.getName(), sessionId, request == null ? null : request.endedAt()));
	}

	/** 열린 세션을 사진과 함께 기록 없이 지운다. 204. 끝난 세션이면 409 SESSION_CLOSED */
	@PostMapping("/{sessionId}/cancel")
	@ResponseStatus(HttpStatus.NO_CONTENT)
	void cancel(Principal principal, @PathVariable String sessionId) {
		sessionService.cancel(principal.getName(), sessionId);
	}

}
