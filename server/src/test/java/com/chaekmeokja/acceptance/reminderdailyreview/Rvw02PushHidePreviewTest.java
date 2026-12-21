package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Request;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * RVW-02 미리보기 숨김을 켜면 푸시에 문장 본문이 실리지 않는다( 본문).
 * 요청 본문은 가짜 APNs가 받은 그대로 본다. 대조는 같은 사용자가 숨김을 끈 다음 날의 푸시다(문장이 하나라 다음 날도 같은 문장이 뽑힌다).
 */
class Rvw02PushHidePreviewTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-02 V33 hidePreview: true → aps.alert.title \"오늘의 문장이 도착했어요\", body 칸 없음, 요청 본문 어디에도 문장 글자가 없음 / 대조: 숨김을 끔 → 본문에 문장")
    void hiddenPreviewSendsNoSentence() {
        LocalDate day = LocalDate.parse("2026-12-14");
        String text = "잠금 화면에 보이면 안 되는 숨긴 문장";
        Reader reader = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul", "hidePreview", true),
                text,
                1);

        tickAtKst("2026-12-14T21:00");

        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        JsonNode body = sent.get(0).json();
        JsonNode alert = body.path("aps").path("alert");
        assertThat(alert.path("title").asString()).isEqualTo("오늘의 문장이 도착했어요");
        assertThat(alert.has("body")).isFalse();
        assertThat(sent.get(0).body())
                .doesNotContain(text)
                .doesNotContain("숨긴 문장")
                .doesNotContain("잠금 화면에");
        assertThat(body.path("reviewId").asString())
                .isEqualTo(push.push(reader.user().id(), day).reviewId());
        assertThat(body.path("highlightId").asString()).isEqualTo(reader.highlightId());

        // 대조: 숨김을 끄면 다음 날 푸시 본문에 문장이 실린다
        TestUser user = refreshed(reader.user());
        ReminderSetup.settings(user, Map.of("hidePreview", false));

        tickAtKst("2026-12-15T21:00");

        List<Request> after = apns().requests(reader.token());
        assertThat(after).hasSize(2);
        JsonNode shown = after.get(1).json();
        assertThat(shown.path("aps").path("alert").path("body").asString()).isEqualTo(text);
        assertThat(after.get(1).body()).contains(text);
    }
}
