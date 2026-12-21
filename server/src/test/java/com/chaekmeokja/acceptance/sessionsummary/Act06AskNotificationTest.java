package com.chaekmeokja.acceptance.sessionsummary;

import static com.chaekmeokja.acceptance.sessionsummary.SummarySetup.summary;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 완료 요약의 {@code askNotification}(ACT-06).
 * 세션 사이에 시계를 조금씩 움직여 "처음 문장을 만든 세션"이 시각으로 갈리게 한다.
 */
class Act06AskNotificationTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "ACT-06 V37 처음 문장을 남긴 세션, notificationAsked: false → true / 같은 사용자의 두 번째 문장 세션 → false / 처음 세션인데 notificationAsked: true → false")
    void asksOnlyOnFirstHighlightSession() {
        TestUser me = signUp();
        WorkerResults worker = new WorkerResults(dataSource);

        SummarySetup.Completed first =
                SummarySetup.completed(me, worker, "처음 문장을 남긴 책", SummarySetup.texts("처음 문장을 남긴 책", 2));
        clock().advance(Duration.ofMinutes(5));
        SummarySetup.Completed second =
                SummarySetup.completed(me, worker, "두 번째로 남긴 책", SummarySetup.texts("두 번째로 남긴 책", 2));

        JsonNode firstBody = expectJson(summary(me, first.sessionId()), 200);
        assertThat(firstBody.get("savedCount").asInt()).isEqualTo(2);
        assertThat(firstBody.get("askNotification").asBoolean()).isTrue();

        JsonNode secondBody = expectJson(summary(me, second.sessionId()), 200);
        assertThat(secondBody.get("savedCount").asInt()).isEqualTo(2);
        assertThat(secondBody.get("askNotification").asBoolean()).isFalse();

        expectJson(SummarySetup.patchSettings(me, Map.of("notificationAsked", true)), 200);
        JsonNode askedBody = expectJson(summary(me, first.sessionId()), 200);
        assertThat(askedBody.get("askNotification").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("ACT-06 V38 사진 0장 세션, 문장 0개 세션 → false, savedCount: 0 / 문장을 모두 지운 첫 세션 뒤의 다음 문장 세션 → false")
    void noAskWithoutHighlightsOrAfterDeletedFirst() {
        WorkerResults worker = new WorkerResults(dataSource);

        // 사진 0장 세션, 문장 0개(건너뛰기로 마쳐 dismissed만) 세션
        TestUser empty = signUp();
        String photoless = SummarySetup.endedWithoutPhotos(empty, "사진 없이 읽은 책");
        JsonNode photolessBody = expectJson(summary(empty, photoless), 200);
        assertThat(photolessBody.get("askNotification").asBoolean()).isFalse();
        assertThat(photolessBody.get("savedCount").asInt()).isEqualTo(0);

        clock().advance(Duration.ofMinutes(5));
        String noHighlights = SummarySetup.completedOnStandardPhoto(empty, worker, "건너뛴 책");
        JsonNode noHighlightsBody = expectJson(summary(empty, noHighlights), 200);
        assertThat(noHighlightsBody.get("askNotification").asBoolean()).isFalse();
        assertThat(noHighlightsBody.get("savedCount").asInt()).isEqualTo(0);

        // 첫 문장 세션의 문장을 모두 지운 뒤의 다음 문장 세션
        TestUser me = signUp();
        SummarySetup.Completed first =
                SummarySetup.completed(me, worker, "문장을 지운 책", SummarySetup.texts("문장을 지운 책", 2));
        // 대조: 지우기 전 첫 세션은 묻는다
        assertThat(expectJson(summary(me, first.sessionId()), 200)
                        .get("askNotification")
                        .asBoolean())
                .isTrue();
        first.highlightIds().forEach(id -> SummarySetup.deleteHighlight(me, id));

        clock().advance(Duration.ofMinutes(5));
        SummarySetup.Completed next = SummarySetup.completed(me, worker, "다음에 남긴 책", SummarySetup.texts("다음에 남긴 책", 2));
        JsonNode nextBody = expectJson(summary(me, next.sessionId()), 200);
        assertThat(nextBody.get("savedCount").asInt()).isEqualTo(2);
        assertThat(nextBody.get("askNotification").asBoolean()).isFalse();
    }
}
