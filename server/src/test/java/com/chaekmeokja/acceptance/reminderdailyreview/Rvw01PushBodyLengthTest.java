package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Request;
import java.nio.charset.StandardCharsets;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * P-RVW-06 푸시 본문의 문장은 150자까지, 넘으면 앞 150자에 {@code …}를 붙인다( 본문, "정책"). APNs 본문 한도 4KB를 넘지 않는다.
 * <p>
 * 긴 문장은 {@code PATCH /highlights/{id}}(MY-05)로 고쳐 만든다. 고친 글은 1000자까지 받는다({@code highlight-edit-max-length}). 되짚어 보기
 * 직접 입력은 500자까지라 1000자 문장을 만들 수 없다. 푸시는 보일 글(고친 글)을 보내므로 세 길이를 모두 같은 방법으로 만든다. DB 도우미는 쓰지
 * 않는다. 글은 한글만, 공백 없이 쓴다(한 글자를 1자로 센다, 고칠 때 앞뒤 공백을 지우는 것과 무관).
 */
class Rvw01PushBodyLengthTest extends ReminderPushTest {

    /** 앞 150자. 글자가 차례로 바뀌어 어디서 잘렸는지 보인다 */
    private static final String FIRST_150 = korean(150, 0);

    @Test
    @DisplayName("RVW-01 P-RVW-06 V34 150자 문장 → 그대로 / 151자 → 앞 150자 + … / 1000자 → 앞 150자 + …, 요청 본문 4096바이트 이하")
    void longSentencesAreCutAt150Chars() {
        LocalDate day = LocalDate.parse("2026-12-16");
        String exact = FIRST_150;
        String oneOver = FIRST_150 + "끝";
        String longest = FIRST_150 + korean(850, 7);
        assertThat(exact).hasSize(150);
        assertThat(oneOver).hasSize(151);
        assertThat(longest).hasSize(1000);
        Reader exactReader = reader(day, "곧 150자로 고칠 문장");
        Reader oneOverReader = reader(day, "곧 151자로 고칠 문장");
        Reader longestReader = reader(day, "곧 1000자로 고칠 문장");
        TodayReviewRequests.editHighlight(exactReader.user(), exactReader.highlightId(), exact);
        TodayReviewRequests.editHighlight(oneOverReader.user(), oneOverReader.highlightId(), oneOver);
        TodayReviewRequests.editHighlight(longestReader.user(), longestReader.highlightId(), longest);

        tickAtKst("2026-12-16T21:00");

        assertThat(alertBody(exactReader)).isEqualTo(exact);
        assertThat(alertBody(oneOverReader)).isEqualTo(FIRST_150 + "…");
        assertThat(alertBody(longestReader)).isEqualTo(FIRST_150 + "…");
        for (Reader reader : List.of(exactReader, oneOverReader, longestReader)) {
            String raw = apns().requests(reader.token()).get(0).body();
            assertThat(raw.getBytes(StandardCharsets.UTF_8).length)
                    .as(reader.token())
                    .isLessThanOrEqualTo(4096);
        }
    }

    private String alertBody(Reader reader) {
        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        return sent.get(0).json().path("aps").path("alert").path("body").asString();
    }

    /** 한글 {@code length}자. {@code offset}에서 시작해 '가'부터 차례로 돈다 */
    private static String korean(int length, int offset) {
        String letters = "가나다라마바사아자차카타파하거너더러머버서어저처커터퍼허";
        StringBuilder text = new StringBuilder(length);
        for (int i = 0; i < length; i++) {
            text.append(letters.charAt((i + offset) % letters.length()));
        }
        return text.toString();
    }
}
