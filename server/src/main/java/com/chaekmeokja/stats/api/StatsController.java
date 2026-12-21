package com.chaekmeokja.stats.api;

import com.chaekmeokja.stats.application.MonthlyStats;
import com.chaekmeokja.stats.application.StatsService;
import java.security.Principal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

/** 기록 탭 */
@RestController
class StatsController {

    private final StatsService stats;

    StatsController(StatsService stats) {
        this.stats = stats;
    }

    /**
     * 한 달의 기록. {@code month}({@code 2026-11})가 없으면 사용자 시간대의 이번 달. 모양이 틀리거나 이번 달보다 뒤면 422
     * {@code VALIDATION_FAILED}.
     */
    @GetMapping("/stats/monthly")
    MonthlyStats monthly(Principal principal, @RequestParam(required = false) String month) {
        return stats.monthly(principal.getName(), month);
    }
}
