package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns.Hold;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * RVW-01·P-RVW-05 확실히 안 간 실패만 다시 보낸다( 결과, ADR 0026).
 * 연결 실패·429·500·503은 {@code push_attempts}가 3이 될 때까지 {@code pending}으로 돌아가 다음 tick에 다시 간다. 시간 초과는 갔을 수도 있어서
 * 보낸 것({@code sent})으로 본다. 다시 보내기도 늦은 발송 한도(P-RVW-04) 안에서만 한다.
 * <p>
 * 시간 초과는 가짜 APNs가 그 토큰의 요청을 붙잡아({@link Hold}) 서버의 요청 제한 시간(테스트 2초)보다 늦게 답하게 해서 만든다. 연결 실패는 그 토큰의
 * 연결을 답 없이 끊어 만든다(가짜 서버 전체를 닫지 않는다). 판정은 이 테스트가 등록한 기기 토큰 경로로 거른다.
 */
class Rvw01PushRetryTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-01 P-RVW-05 V28 가짜 APNs가 503 → 행 pending, push_attempts 1 / 다음 tick에 200 → sent, 요청 모두 2번 / 503 세 번 → failed, 요청 3번, 네 번째 tick은 요청 0")
    void retriesServiceUnavailableUpToThreeTimes() {
        LocalDate day = LocalDate.parse("2026-12-01");
        Reader recovers = reader(day, "다음 차례에 받는 문장");
        Reader keepsFailing = reader(day, "세 번 모두 실패하는 문장");
        apns().respond(recovers.token(), 503, "ServiceUnavailable");
        apns().respond(keepsFailing.token(), 503, "ServiceUnavailable");

        tickAtKst("2026-12-01T21:00");
        assertThat(apns().requests(recovers.token())).hasSize(1);
        PushRows.Push afterFirst = push.push(recovers.user().id(), day);
        assertThat(afterFirst.status()).isEqualTo("pending");
        assertThat(afterFirst.attempts()).isEqualTo(1);

        apns().respond(recovers.token(), 200, "");
        tickAtKst("2026-12-01T21:01");
        assertThat(apns().requests(recovers.token())).hasSize(2);
        assertThat(push.push(recovers.user().id(), day).status()).isEqualTo("sent");

        tickAtKst("2026-12-01T21:02");
        assertThat(apns().requests(keepsFailing.token())).hasSize(3);
        assertThat(push.push(keepsFailing.user().id(), day).status()).isEqualTo("failed");

        tickAtKst("2026-12-01T21:03");
        assertThat(apns().requests(keepsFailing.token())).hasSize(3);
        // 이미 sent인 행도 다시 가지 않는다
        assertThat(apns().requests(recovers.token())).hasSize(2);
    }

    @Test
    @DisplayName("RVW-01 P-RVW-05 V29 가짜 APNs가 시간 초과보다 늦게 답함 → sent, 다시 보내지 않음")
    void timeoutCountsAsSent() {
        LocalDate day = LocalDate.parse("2026-12-02");
        Reader reader = reader(day, "시간 초과로 끝난 문장");
        Hold slow = apns().hold(reader.token());

        // 서버는 요청 제한 시간(2초)이 지나면 기다리기를 그만두고 tick을 끝낸다. 가짜는 그때까지 답하지 않는다
        tickAtKst("2026-12-02T21:00");
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("sent");
        slow.release();

        tickAtKst("2026-12-02T21:01");
        tickAtKst("2026-12-02T21:02");
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("sent");
    }

    @Test
    @DisplayName(
            "RVW-01 P-RVW-05 V49 429 → pending, 기기 행 남음 / 500 → pending / 연결 실패(가짜 서버를 닫음) → pending, 셋 다 push_attempts 1")
    void tooManyRequestsServerErrorAndConnectionFailureGoBackToPending() {
        LocalDate day = LocalDate.parse("2026-12-03");
        Reader throttled = reader(day, "429를 받은 문장");
        Reader serverError = reader(day, "500을 받은 문장");
        Reader disconnected = reader(day, "연결이 끊긴 문장");
        apns().respond(throttled.token(), 429, "TooManyRequests");
        apns().respond(serverError.token(), 500, "InternalServerError");
        apns().disconnect(disconnected.token());

        tickAtKst("2026-12-03T21:00");

        assertThat(apns().requests(List.of(throttled.token(), serverError.token(), disconnected.token())))
                .hasSize(3);
        for (Reader reader : List.of(throttled, serverError, disconnected)) {
            PushRows.Push row = push.push(reader.user().id(), day);
            assertThat(row.status()).as(reader.token()).isEqualTo("pending");
            assertThat(row.attempts()).as(reader.token()).isEqualTo(1);
        }
        assertThat(push.deviceExists(throttled.deviceId())).isTrue();
        assertThat(push.deviceExists(serverError.deviceId())).isTrue();
        assertThat(push.deviceExists(disconnected.deviceId())).isTrue();
    }

    /*
     * 대조 사용자는 다음 날 알림인 사용자다. 같은 날 같은 시각이면 21:01 tick이 한도 밖 장면의 사용자도 다시 보내 버리기 때문이다.
     */
    @Test
    @DisplayName("RVW-01 P-RVW-04 V52 21:00에 503 → pending, 22:00 이후 tick → 요청 0, 행 pending / 대조: 21:01 tick → 다시 보냄")
    void doesNotRetryAfterTheLateLimit() {
        LocalDate day = LocalDate.parse("2026-12-04");
        LocalDate controlDay = LocalDate.parse("2026-12-05");
        Reader late = reader(day, "한도가 지나 다시 안 가는 문장");
        Reader control = reader(controlDay, "한도 안에서 다시 가는 문장");
        apns().respond(late.token(), 503, "ServiceUnavailable");
        apns().respond(control.token(), 503, "ServiceUnavailable");

        tickAtKst("2026-12-04T21:00");
        assertThat(apns().requests(late.token())).hasSize(1);
        assertThat(push.push(late.user().id(), day).status()).isEqualTo("pending");

        tickAtKst("2026-12-04T22:00");
        tickAtKst("2026-12-04T22:30");
        assertThat(apns().requests(late.token())).hasSize(1);
        assertThat(push.push(late.user().id(), day).status()).isEqualTo("pending");

        // 대조: 한도 안의 다음 tick은 다시 보낸다
        tickAtKst("2026-12-05T21:00");
        assertThat(apns().requests(control.token())).hasSize(1);
        tickAtKst("2026-12-05T21:01");
        assertThat(apns().requests(control.token())).hasSize(2);
    }
}
