package com.chaekmeokja.acceptance.reminderdailyreview;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Request;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * RVW-01·RVW-03 푸시 본문에 오늘 문장과 공개 ID가 실린다( 본문).
 * 앱은 본문의 {@code highlightId}로 {@code GET /highlights/{id}}를 불러 카드를 그린다. 오늘 문장이 {@code confirmed}가 아니면 보내지 않는다(V53).
 * 문장은 모두 150자 이하라 자르지 않는다(자르기는 다른 단위).
 */
class Rvw01PushBodyTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-01 V32 보통 → 본문 aps.alert.title \"예전에 남긴 문장, 다시 꺼내 볼까요?\", aps.alert.body = 오늘 문장(고친 글이면 고친 글), reviewId·highlightId 공개 ID")
    void bodyCarriesTodaysEditedSentenceAndPublicIds() {
        LocalDate day = LocalDate.parse("2026-11-27");
        Reader reader = reader(day, "원래 글은 이렇게 읽혔다");
        TodayReviewRequests.editHighlight(reader.user(), reader.highlightId(), "고친 글로 다시 먹는 문장");

        tickAtKst("2026-11-27T21:00");

        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        JsonNode body = sent.get(0).json();
        String reviewId = push.push(reader.user().id(), day).reviewId();
        assertThat(body.path("aps").path("alert").path("title").asString()).isEqualTo("예전에 남긴 문장, 다시 꺼내 볼까요?");
        assertThat(body.path("aps").path("alert").path("body").asString()).isEqualTo("고친 글로 다시 먹는 문장");
        assertThat(body.path("reviewId").asString()).startsWith("rv_").isEqualTo(reviewId);
        assertThat(body.path("highlightId").asString()).startsWith("hl_").isEqualTo(reader.highlightId());
    }

    @Test
    @DisplayName("RVW-03 V35 푸시의 highlightId로 GET /highlights/{id} → 200, 같은 문장")
    void pushHighlightIdOpensTheSameSentence() {
        LocalDate day = LocalDate.parse("2026-11-28");
        Reader reader = reader(day, "알림을 눌러 다시 보는 문장");

        tickAtKst("2026-11-28T21:00");

        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        JsonNode body = sent.get(0).json();
        String highlightId = body.path("highlightId").asString();
        TestUser user = refreshed(reader.user());
        JsonNode highlight = expectJson(
                user.api().get().uri("/highlights/{highlightId}", highlightId).exchange(), 200);
        assertThat(highlight.get("id").asString()).isEqualTo(reader.highlightId());
        assertThat(highlight.get("text").asString())
                .isEqualTo("알림을 눌러 다시 보는 문장")
                .isEqualTo(body.path("aps").path("alert").path("body").asString());
    }

    @Test
    @DisplayName(
            "RVW-04 P-RVW-03 V53 오늘 문장 A의 review_status를 dismissed로 바꿈(DB) → todayReview: null, 21:00 요청 0 / 대조: confirmed로 되돌림 → 다시 A")
    void dismissedTodaysSentenceIsNotSent() {
        LocalDate day = LocalDate.parse("2026-11-29");
        Reader reader = reader(day, "내려놓았다가 되돌린 문장 A");

        tickAtKst("2026-11-29T20:00");
        String reviewId = push.push(reader.user().id(), day).reviewId();
        push.setReviewStatus(reader.highlightId(), "dismissed");
        TestUser user = refreshed(reader.user());
        assertThat(TodayReviewRequests.todayReview(user).isNull()).isTrue();

        tickAtKst("2026-11-29T21:00");
        assertThat(apns().requests(reader.token())).isEmpty();

        // 대조: 되돌리면 같은 날 행이 다시 A를 보여 주고, 다음 정한 시각에 그 기기로 간다
        push.setReviewStatus(reader.highlightId(), "confirmed");
        user = refreshed(user);
        JsonNode restored = TodayReviewRequests.todayReview(user);
        assertThat(restored.isObject()).isTrue();
        assertThat(restored.get("reviewId").asString()).isEqualTo(reviewId);
        assertThat(restored.get("highlight").get("id").asString()).isEqualTo(reader.highlightId());

        tickAtKst("2026-11-30T21:00");
        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        assertThat(sent.get(0).json().path("highlightId").asString()).isEqualTo(reader.highlightId());
    }
}
