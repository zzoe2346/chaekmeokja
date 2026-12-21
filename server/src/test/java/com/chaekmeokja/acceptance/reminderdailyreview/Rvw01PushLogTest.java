package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Hold;
import com.chaekmeokja.acceptance.support.FakeApns.Request;
import com.chaekmeokja.acceptance.support.LogCapture;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * RVW-01 푸시 로그에 문장·토큰·JWT를 남기지 않는다(위험: 데이터노출).
 * 남기는 것은 {@code reviewId}, 기기 수, HTTP 상태, APNs {@code reason}, 예외 종류다. 서버 로그는 HTTP로 볼 수 없어 같은 JVM의 로그를 모아
 * 본다({@link LogCapture}).
 * <p>
 * 대조는 실패한 행(503·410·시간 초과)의 {@code reviewId}가 로그에 있는 것이다. 그래서 "로그를 아예 안 남겨서 통과"가 되지 않는다.
 */
class Rvw01PushLogTest extends ReminderPushTest {

    @Test
    @DisplayName("RVW-01 V36 보내기 성공·503·410·시간 초과를 모두 거친 로그 → 문장 글자, 푸시 토큰, JWT가 한 번도 없음 / 대조: reviewId는 있음")
    void pushLogsHaveNoSentenceTokenOrJwt() {
        LocalDate day = LocalDate.parse("2026-12-08");
        Reader delivered = reader(day, "로그에 없어야 하는 성공한 푸시의 문장");
        Reader unavailable = reader(day, "로그에 없어야 하는 503 푸시의 문장");
        Reader unregistered = reader(day, "로그에 없어야 하는 410 푸시의 문장");
        Reader slow = reader(day, "로그에 없어야 하는 시간 초과 푸시의 문장");
        List<Reader> readers = List.of(delivered, unavailable, unregistered, slow);
        apns().respond(unavailable.token(), 503, "ServiceUnavailable");
        apns().respond(unregistered.token(), 410, "Unregistered");
        Hold hold = apns().hold(slow.token());

        String logs;
        try (LogCapture capture = LogCapture.start()) {
            tickAtKst("2026-12-08T21:00");
            tickAtKst("2026-12-08T21:01");
            // 준비: 모으기가 도는지 보는 표시
            capture.mark("V36 로그 모으기 표시");
            logs = capture.text();
        } finally {
            hold.release();
        }

        List<String> tokens = readers.stream().map(Reader::token).toList();
        List<Request> requests = apns().requests(tokens);
        assertThat(logs).contains("V36 로그 모으기 표시");
        // 준비: 네 경우가 모두 가짜 APNs에 닿았다(503은 다시 보내 2번)
        for (Reader reader : readers) {
            assertThat(apns().requests(reader.token())).as(reader.token()).isNotEmpty();
        }
        List<String> secrets = new ArrayList<>();
        for (Reader reader : readers) {
            secrets.add(reader.token());
        }
        secrets.add("로그에 없어야 하는");
        secrets.add("푸시의 문장");
        for (Request request : requests) {
            secrets.add(request.jwt().raw());
            secrets.add(request.header("authorization"));
        }
        for (String secret : secrets) {
            assertThat(secret).isNotBlank();
            assertThat(logs).doesNotContain(secret);
        }

        // 대조: 실패한 행의 reviewId는 남는다
        for (Reader reader : List.of(unavailable, unregistered, slow)) {
            String reviewId = push.push(reader.user().id(), day).reviewId();
            assertThat(reviewId).startsWith("rv_");
            assertThat(logs).contains(reviewId);
        }
    }
}
