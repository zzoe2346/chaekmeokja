package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Request;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 오늘의 문장 푸시 제목을 앱 말에 맞춘다. 옛 제목("먹은 문장")이 아니라 "남긴 문장"이다.
 */
class Seo235PushTitleTest extends ReminderPushTest {

    @Test
    @DisplayName("SEO-235 21:00 오늘의 문장 푸시 → aps.alert.title \"예전에 남긴 문장, 다시 꺼내 볼까요?\"")
    void pushTitleUsesAppWording() {
        LocalDate day = LocalDate.parse("2026-12-03");
        Reader reader = reader(day, "제목을 바꾼 뒤에 받는 문장");

        tickAtKst("2026-12-03T21:00");

        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        JsonNode body = sent.get(0).json();
        assertThat(body.path("aps").path("alert").path("title").asString()).isEqualTo("예전에 남긴 문장, 다시 꺼내 볼까요?");
        assertThat(body.path("aps").path("alert").path("body").asString()).isEqualTo("제목을 바꾼 뒤에 받는 문장");
    }
}
