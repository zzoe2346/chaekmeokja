package com.chaekmeokja.highlight.api;

import java.util.List;
import org.jspecify.annotations.Nullable;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 해보기를 뺀 뒤 2.2.0 이하 앱을 위해 남긴 {@code GET /actions}. 늘 빈 목록이다. 없으면 그 앱의 해보기 탭이 "불러오지 못했어요"가 된다.
 * 로그인이 필요하다. 쿼리({@code status}, {@code bookId}, {@code cursor}, {@code limit})는 보지 않는다.
 * 최소 지원 버전을 2.3.0 이상으로 올리면 지운다.
 */
@RestController
class LegacyActionsController {

    @GetMapping("/actions")
    EmptyActionPage list() {
        return EmptyActionPage.EMPTY;
    }

    /** 2.2.0 앱의 해보기 목록 모양. {@code items}는 늘 비고 {@code nextCursor}는 늘 {@code null}이다 */
    record EmptyActionPage(List<String> items, @Nullable String nextCursor, Counts counts) {

        static final EmptyActionPage EMPTY = new EmptyActionPage(List.of(), null, new Counts(0, 0));

        record Counts(int todo, int done) {}
    }
}
