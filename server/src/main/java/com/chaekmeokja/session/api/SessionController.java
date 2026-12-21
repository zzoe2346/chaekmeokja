package com.chaekmeokja.session.api;

import com.chaekmeokja.session.application.SessionService;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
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
        return SessionResponse.from(sessionService.start(principal.getName(), request.bookId(), request.scan()));
    }

    /** SES-02 */
    @GetMapping("/{sessionId}")
    SessionResponse get(Principal principal, @PathVariable String sessionId) {
        return SessionResponse.from(sessionService.get(principal.getName(), sessionId));
    }

    /** SES-03. 이미 끝난 세션이면 지금 값을 그대로 준다 */
    @PostMapping("/{sessionId}/end")
    SessionResponse end(
            Principal principal,
            @PathVariable String sessionId,
            @RequestBody(required = false) EndSessionRequest request) {
        return SessionResponse.from(
                sessionService.end(principal.getName(), sessionId, request == null ? null : request.endedAt()));
    }

    /**
     * 서랍의 세션(책 없는 세션)에 책을 고른다. 200 + 세션. 이미 책이 있으면 409 SESSION_BOOK_ALREADY_SET, {@code done}이면 409
     * SESSION_CLOSED
     */
    @PatchMapping("/{sessionId}/book")
    SessionResponse chooseBook(
            Principal principal, @PathVariable String sessionId, @RequestBody ChooseBookRequest request) {
        return SessionResponse.from(sessionService.chooseBook(principal.getName(), sessionId, request.bookId()));
    }

    /** 열린 세션을 사진과 함께 기록 없이 지운다. 204. 책 있는 끝난 세션이면 409 SESSION_CLOSED. 책 없는 세션(서랍)은 상태와 상관없이 지운다 */
    @PostMapping("/{sessionId}/cancel")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void cancel(Principal principal, @PathVariable String sessionId) {
        sessionService.cancel(principal.getName(), sessionId);
    }
}
