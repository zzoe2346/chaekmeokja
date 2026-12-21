package com.chaekmeokja.acceptance.highlightmysentences;

import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.detail;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.put;
import static com.chaekmeokja.acceptance.highlightmysentences.FeelRequests.save;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Completed;
import com.chaekmeokja.acceptance.highlightmysentences.MySentenceSetup.Page;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 감상을 저장·고침·길이 초과(422)·지우기 하는 동안 서버 로그와 이벤트 기록에 한 줄 감상 글이 없다(로그와 이벤트에 문장 본문을 남기지 않는다,
 * [위험: 데이터노출]). 로그는 HTTP로 볼 수 없어 {@link LogCapture}로 모으고, 이벤트는 {@code event_publication}을 {@link FeelRows}로
 * 본다. 감상 글마다 다른 테스트와 겹치지 않는 고유 글(UUID)을 넣어 그것으로 찾는다.
 */
class FeelLogTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("FEEL V18 감상 저장·고침·memo 501자 422·세 칸 빈 지우기 중 남은 로그와 event_publication에 memo 글이 없다")
    void noMemoInLogsOrEvents() {
        WorkerResults worker = new WorkerResults(dataSource);
        MySentenceRows rows = new MySentenceRows(dataSource);
        FeelRows feelings = new FeelRows(dataSource);
        TestUser user = signUp();
        Completed c = MySentenceSetup.complete(
                user, worker, MySentenceSetup.addBook(user, "로그를 볼 감상 책"), Page.of("로그를 볼 감상의 문장"));
        String id = rows.confirmed(c.sessionId(), "로그를 볼 감상의 문장");
        String savedToken = UUID.randomUUID().toString().replace("-", "");
        String editedToken = UUID.randomUUID().toString().replace("-", "");
        String rejectedToken = UUID.randomUUID().toString().replace("-", "");
        String saved = "로그에 남으면 안 되는 감상 " + savedToken;
        String edited = "고쳐 쓴 감상도 남으면 안 된다 " + editedToken;
        String rejected = "길어서 거절된 감상 " + rejectedToken + " " + "가".repeat(500);

        String logs;
        try (LogCapture capture = LogCapture.start()) {
            capture.mark("감상 로그 모으기 시작");
            expectJson(save(user, id, 4, List.of("comfort"), saved), 200);
            expectJson(save(user, id, 2, List.of("question", "resolve"), edited), 200);
            expectError(save(user, id, 2, List.of("question"), rejected), 422, "VALIDATION_FAILED");
            JsonNode read = expectJson(detail(user, id), 200);
            assertThat(read.get("feeling").get("memo").asString()).isEqualTo(edited);
            assertThat(expectJson(put(user, id, new LinkedHashMap<>()), 200)
                            .get("feeling")
                            .isNull())
                    .isTrue();
            logs = capture.text();
        }

        assertThat(logs).contains("감상 로그 모으기 시작");
        assertThat(logs).doesNotContain(savedToken).doesNotContain(editedToken).doesNotContain(rejectedToken);
        assertThat(logs).doesNotContain(saved).doesNotContain(edited);
        assertThat(feelings.eventsContaining(savedToken)).isZero();
        assertThat(feelings.eventsContaining(editedToken)).isZero();
        assertThat(feelings.eventsContaining(rejectedToken)).isZero();
    }
}
