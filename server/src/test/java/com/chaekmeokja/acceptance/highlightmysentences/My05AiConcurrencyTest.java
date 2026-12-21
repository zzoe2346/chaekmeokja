package com.chaekmeokja.acceptance.highlightmysentences;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.My05AiRequests.Result;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.TextCorrectorTest;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 하루 횟수는 동시에 와도 한도를 넘지 않는다(Decisions
 * "[위험: 동시성] 하루 횟수 세기"). 같은 사용자의 같은 날 줄 하나를 다섯 요청이 함께 올리는 조합이다. 읽고 비교한 뒤 쓰면 둘 이상이 49를 읽고
 * 지나간다.
 */
class My05AiConcurrencyTest extends TextCorrectorTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("MY-05 V54 49번 쓴 뒤 동시에 5번 → 200 하나, 429 넷, 줄의 count 50, 교정기 호출 50번")
    void concurrentRequestsDoNotPassLimit() {
        TestUser user = signUp();
        String text = "동시에 다섯 번 고쳐 보는 문장이다.";
        String bookId = MySentenceSetup.addBook(user, "동시에 고치는 책");
        Completed c = MySentenceSetup.complete(user, new WorkerResults(dataSource), bookId, Page.of(text));
        String id = new MySentenceRows(dataSource).confirmed(c.sessionId(), text);
        corrector().echo();
        for (int i = 1; i <= 49; i++) {
            assertThat(My05AiRequests.call(user, id).status()).as(i + "번째").isEqualTo(200);
        }

        List<Result> results = Concurrently.run(5, i -> My05AiRequests.call(user, id));

        assertThat(results).filteredOn(r -> r.status() == 200).hasSize(1);
        assertThat(results)
                .filteredOn(r -> r.status() == 429)
                .hasSize(4)
                .allSatisfy(r -> assertThat(r.code()).isEqualTo("RATE_LIMITED"));
        LocalDate today = LocalDate.ofInstant(clock().now(), ZoneOffset.UTC);
        assertThat(new My05AiRows(dataSource).usage(user.id(), today)).isEqualTo(50);
        assertThat(corrector().calls()).isEqualTo(50);
    }
}
