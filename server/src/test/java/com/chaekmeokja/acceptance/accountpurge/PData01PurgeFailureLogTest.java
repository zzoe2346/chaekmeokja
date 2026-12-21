package com.chaekmeokja.acceptance.accountpurge;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;

/**
 * P-DATA-01 지우기 실패 로그에는 예외 종류와 내부 사용자 ID(bigint)만 남기고, 이메일·{@code us_} 사용자 ID·문장은 남기지 않는다
 * (V8). V5(실패)와 V7(기한 넘김) 장면을 다시 만든다.
 * A는 문장이 있는 계정({@link PurgeSetup#fullAccount})이라 로그에 실릴 수 있는 글이 있다.
 * <p>
 * "예외 종류 이름"은 {@code …Exception}으로 끝나는 클래스 이름 낱말로 본다. 트리거 예외가 서버에 닿을 때 JDBC·JPA·Spring 중 어느 층의
 * 예외로 감싸이는지는 구현이 정하기 때문이다.
 */
class PData01PurgeFailureLogTest extends AcceptanceTest {

    private static final Pattern EXCEPTION_NAME = Pattern.compile("\\b[A-Z][A-Za-z0-9]*(Exception|Error)\\b");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Test
    @DisplayName(
            "P-DATA-01 V8 V5의 실패 로그: WARN 이상 줄이 하나이고 그 줄에 예외 종류 이름과 A의 내부 숫자 ID / V5·V7의 로그 어디에도 이메일, us_ 사용자 ID, 문장 본문이 없음")
    void failureLogHasOnlyTypeAndInternalId() {
        PurgeRows rows = new PurgeRows(dataSource);
        AccountPurges purges = new AccountPurges(context);
        WorkerResults worker = new WorkerResults(dataSource);
        clock().set(PurgeSetup.nextBase());
        PurgeSetup.drain(purges, rows, clock().now());

        TestUser a = signUp();
        TestUser c = signUp();
        PurgeSetup.fullAccount(a, worker, rows, "실패 로그를 볼 계정의 책", clock().now());
        PurgeSetup.endedAccount(c, "함께 지울 계정의 책");
        long aId = rows.internalId(a.id());
        assertThat(a.identity().email()).as("준비: 이메일이 있는 계정").isNotNull();
        assertThat(c.identity().email()).as("준비: 이메일이 있는 계정").isNotNull();
        PurgeSetup.deleteAccount(a);
        PurgeSetup.deleteAccount(c);

        List<String> texts = new ArrayList<>();
        try (PurgeRows.Blocker blocker = rows.blockSessionDelete(aId)) {
            clock().advance(Duration.ofDays(1));
            try (LogCapture logs = LogCapture.start()) {
                logs.mark("V5 purge 시작");
                purges.purge();

                assertThat(logs.text()).contains("V5 purge 시작");
                List<String> warnings = logs.atLeast("WARN");
                assertThat(warnings).hasSize(1);
                assertThat(warnings.getFirst())
                        .containsPattern(EXCEPTION_NAME)
                        .containsPattern("(?<![0-9])" + aId + "(?![0-9])");
                texts.add(logs.text());
            }
            assertThat(rows.count(aId, "users")).as("준비: 실패해 남음").isEqualTo(1);

            clock().advance(Duration.ofDays(7));
            try (LogCapture logs = LogCapture.start()) {
                logs.mark("V7 purge 시작");
                purges.purge();

                assertThat(logs.text()).contains("V7 purge 시작");
                texts.add(logs.text());
            }
        }

        for (String text : texts) {
            assertThat(text)
                    .doesNotContain(
                            a.id(), c.id(), a.identity().email(), c.identity().email());
            for (int idx = 0; idx < 10; idx++) {
                assertThat(text).doesNotContain(WorkerResults.text(idx));
            }
        }
    }
}
