package com.chaekmeokja.review.api;

import com.chaekmeokja.review.application.SessionSummary;
import com.chaekmeokja.review.application.SessionSummaryService;
import java.security.Principal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/**
 * 오늘의 독서 요약. 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
class SessionSummaryController {

    private final SessionSummaryService summaries;

    SessionSummaryController(SessionSummaryService summaries) {
        this.summaries = summaries;
    }

    /** ACT-05·06. 200 + 오늘의 독서 요약 */
    @GetMapping("/sessions/{sessionId}/summary")
    SessionSummary get(Principal principal, @PathVariable String sessionId) {
        return summaries.summary(principal.getName(), sessionId);
    }
}
