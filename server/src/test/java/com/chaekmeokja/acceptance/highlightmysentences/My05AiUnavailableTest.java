package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 교정기가 늦거나 실패하면 503이고 문장은 그대로다.
 * <p>
 * 제한 시간은 {@code ai-correction-timeout}이다. 운영은 10초이고 테스트는 {@link TextCorrectorTest#CORRECTION_TIMEOUT_SECONDS}초로
 * 줄였다. 가짜는 Verify대로 11초 기다리고, 서버는 가짜가 답하기 전에 끊고 답해야 한다.
 */
class My05AiUnavailableTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V50 교정기가 11초 기다림 / 예외 → 503 AI_CORRECTION_UNAVAILABLE, 문장 그대로")
    void slowOrFailingCorrectorIsUnavailable() {
        TestUser user = signUp();
        String text = "늦게 오는 답을 기다리는 문장이다.";
        String bookId = MySentenceSetup.addBook(user, "기다리는 책");
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        String id = new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
        My05AiRows rows = new My05AiRows(dataSource);
        Map<String, Object> before = rows.highlight(id);
        Duration slow = Duration.ofSeconds(11);
        corrector().delayNext(slow, "늦게 오는 답을 기다리던 문장이다.");
        corrector().failNext();

        // 11초 기다림
        long started = System.nanoTime();
        expectError(My05AiRequests.correct(user, id), 503, "AI_CORRECTION_UNAVAILABLE");
        Duration elapsed = Duration.ofNanos(System.nanoTime() - started);
        assertThat(elapsed).isLessThan(slow.minusSeconds(2));
        assertThat(rows.highlight(id)).isEqualTo(before);

        // 예외
        expectError(My05AiRequests.correct(user, id), 503, "AI_CORRECTION_UNAVAILABLE");
        assertThat(rows.highlight(id)).isEqualTo(before);
        assertThat(rows.highlight(id).get("edited_text")).isNull();
        assertThat(corrector().calls()).isEqualTo(2);
    }
}
