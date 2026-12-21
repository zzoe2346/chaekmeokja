package com.chaekmeokja.acceptance.highlightmysentences;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My05AiRequests.Result;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * AI로 고치기 하루 횟수(P-MY-03, R1): 사용자당 하루(UTC) 50번, 실패도 센다. 넘으면 429와 다음 UTC 자정까지의 {@code Retry-After}
 * (설정 {@code ai-correction-daily-limit}).
 * 하루의 경계는 서버 시계({@code TestClock})의 UTC 날짜다.
 */
class My05AiDailyLimitTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "MY-05 P-MY-03 V52 하루 50번째 → 200, 51번째 → 429 RATE_LIMITED와 Retry-After(다음 UTC 자정까지 초), 교정기 호출 50번 / 23:00:00Z일 때 51번째 → Retry-After: 3600 / 다음 UTC 날로 → 200")
    void fiftyPerUtcDay() {
        // 자정 경계에서 떨어진 시각에서 시작한다. 토큰도 이 시각에 받는다
        clock().set(Instant.parse("2026-11-02T12:00:00Z"));
        TestUser user = signUp();
        String id = sentence(user, "하루에 쉰 번 고치는 책", "하루에 쉰 번까지 고쳐 볼 수 있는 문장이다.");
        corrector().echo();

        for (int i = 1; i <= 49; i++) {
            assertThat(My05AiRequests.call(user, id).status()).as(i + "번째").isEqualTo(200);
        }
        assertThat(My05AiRequests.call(user, id).status()).as("50번째").isEqualTo(200);

        Result fiftyFirst = My05AiRequests.call(user, id);
        assertThat(fiftyFirst.status()).isEqualTo(429);
        assertThat(fiftyFirst.code()).isEqualTo("RATE_LIMITED");
        assertThat(fiftyFirst.retryAfter()).isEqualTo("43200");
        assertThat(corrector().calls()).isEqualTo(50);

        // 같은 UTC 날 23:00:00Z: 다음 자정까지 3600초
        clock().set(Instant.parse("2026-11-02T23:00:00Z"));
        user = refreshed(user);
        Result late = My05AiRequests.call(user, id);
        assertThat(late.status()).isEqualTo(429);
        assertThat(late.code()).isEqualTo("RATE_LIMITED");
        assertThat(late.retryAfter()).isEqualTo("3600");
        assertThat(corrector().calls()).isEqualTo(50);

        // 다음 UTC 날
        clock().set(Instant.parse("2026-11-03T00:00:00Z"));
        user = refreshed(user);
        assertThat(My05AiRequests.call(user, id).status()).isEqualTo(200);
        assertThat(corrector().calls()).isEqualTo(51);
        My05AiRows rows = new My05AiRows(dataSource);
        assertThat(rows.usage(user.id(), LocalDate.parse("2026-11-02"))).isEqualTo(50);
        assertThat(rows.usage(user.id(), LocalDate.parse("2026-11-03"))).isEqualTo(1);
    }

    @Test
    @DisplayName("MY-05 P-MY-03 V53 교정기가 50번 실패(503) → 51번째 429")
    void failuresCount() {
        TestUser user = signUp();
        String id = sentence(user, "실패도 세는 책", "실패한 호출도 하루 횟수에 든다.");
        corrector().failAlways();

        for (int i = 1; i <= 50; i++) {
            Result failed = My05AiRequests.call(user, id);
            assertThat(failed.status()).as(i + "번째").isEqualTo(503);
            assertThat(failed.code()).as(i + "번째").isEqualTo("AI_CORRECTION_UNAVAILABLE");
        }
        assertThat(corrector().calls()).isEqualTo(50);

        Result fiftyFirst = My05AiRequests.call(user, id);
        assertThat(fiftyFirst.status()).isEqualTo(429);
        assertThat(fiftyFirst.code()).isEqualTo("RATE_LIMITED");
        assertThat(corrector().calls()).isEqualTo(50);
    }

    @Test
    @DisplayName("MY-05 V55 A가 50번 쓴 뒤 B → 200. 대조: A → 429")
    void limitIsPerUser() {
        TestUser a = signUp();
        TestUser b = signUp();
        String aId = sentence(a, "A가 고치는 책", "A가 하루 한도까지 고쳐 본 문장이다.");
        String bId = sentence(b, "B가 고치는 책", "B는 아직 한 번도 고치지 않은 문장이다.");
        corrector().echo();

        for (int i = 1; i <= 50; i++) {
            assertThat(My05AiRequests.call(a, aId).status()).as("A " + i + "번째").isEqualTo(200);
        }

        assertThat(My05AiRequests.call(b, bId).status()).isEqualTo(200);
        Result aAgain = My05AiRequests.call(a, aId);
        assertThat(aAgain.status()).isEqualTo(429);
        assertThat(aAgain.code()).isEqualTo("RATE_LIMITED");
        assertThat(corrector().calls()).isEqualTo(51);
    }

    private String sentence(TestUser user, String bookTitle, String text) {
        String bookId = MySentenceSetup.addBook(user, bookTitle);
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        return new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
    }
}
