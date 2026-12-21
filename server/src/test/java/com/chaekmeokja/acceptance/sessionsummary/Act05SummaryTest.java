package com.chaekmeokja.acceptance.sessionsummary;

import static com.chaekmeokja.acceptance.sessionsummary.SummarySetup.summary;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.sessionsummary.SummarySetup.PhotoSession;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 오늘의 독서 요약(ACT-05). 해보기를 뺀 뒤에도 남는 칸만 본다.
 */
class Act05SummaryTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("ACT-05 V36 사진 4장, 문장 3개 → photoCount: 4, savedCount: 3, readSeconds는 세션 값, actions 칸 없음")
    void summaryOfReviewedSession() {
        TestUser me = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String title = "요약을 보는 책";

        // 사진 4장, 40분 읽고 끝냄. 사진 1에서 2문장, 사진 2에서 1문장을 고르고 사진 3·4는 고르지 않는다
        PhotoSession s = SummarySetup.openWithPhotos(me, title, 4);
        clock().advance(Duration.ofMinutes(40));
        SummarySetup.end(me, s.sessionId());
        List<String> photo1 = List.of("요약 책의 첫 문장입니다.", "요약 책의 둘째 문장입니다.");
        List<String> photo2 = List.of("요약 책의 셋째 문장입니다.");
        SummarySetup.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(0), photo1, 0, 1);
        SummarySetup.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(1), photo2, 0);
        SummarySetup.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(2), List.of("고르지 않은 문장입니다."));
        SummarySetup.writeAndSelect(me, worker, s.sessionId(), s.photoIds().get(3), List.of("역시 고르지 않은 문장."));
        JsonNode completed = SummarySetup.complete(me, s.sessionId());
        assertThat(completed.get("highlightIds")).hasSize(3);
        assertThat(completed.get("next").asString()).isEqualTo("summary");

        int sessionReadSeconds = expectJson(SummarySetup.session(me, s.sessionId()), 200)
                .get("readSeconds")
                .asInt();
        assertThat(sessionReadSeconds).isEqualTo(2400);

        JsonNode body = expectJson(summary(me, s.sessionId()), 200);
        assertThat(body.get("photoCount").asInt()).isEqualTo(4);
        assertThat(body.get("savedCount").asInt()).isEqualTo(3);
        assertThat(body.get("readSeconds").asInt()).isEqualTo(sessionReadSeconds);
        assertThat(body.has("actions")).isFalse();
    }

    @Test
    @DisplayName("ACT-05 V39 열린 세션 → 409 INVALID_STATE / 사진 없이 끝난 세션 → 200")
    void openSessionIsRejectedAndPhotolessEndedIsAnswered() {
        TestUser me = signUp();
        // 사용자당 열린 세션은 하나라, 사진 없이 끝낸 세션을 먼저 만든 뒤 열린 세션을 시작한다
        String photoless = SummarySetup.endedWithoutPhotos(me, "사진 없이 읽은 책");

        String open = SummarySetup.startSession(me, "아직 읽는 책");
        expectError(summary(me, open), 409, "INVALID_STATE");

        JsonNode body = expectJson(summary(me, photoless), 200);
        assertThat(body.get("photoCount").asInt()).isEqualTo(0);
        assertThat(body.get("savedCount").asInt()).isEqualTo(0);
        assertThat(body.get("askNotification").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("ACT-05 V54 (위험: 권한) 남의 세션 요약 → 404 / 내 세션 → 200")
    void othersSessionsAreHidden() {
        TestUser owner = signUp();
        TestUser stranger = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        SummarySetup.Completed c = SummarySetup.completed(owner, worker, "주인의 세션 책", SummarySetup.texts("주인의 세션 책", 2));

        expectError(summary(stranger, c.sessionId()), 404, "NOT_FOUND");

        // 대조: 주인은 200
        assertThat(expectJson(summary(owner, c.sessionId()), 200)
                        .get("savedCount")
                        .asInt())
                .isEqualTo(2);
    }

    @Test
    @DisplayName("ACT-05 V56 요약 토큰 없음 → 401 UNAUTHORIZED")
    void summaryRequiresLogin() {
        String session = "se_" + UUID.randomUUID().toString().replace("-", "");
        expectLoginRequired(
                api(),
                c -> c.get().uri("/sessions/{sessionId}/summary", session).exchange());
    }
}
