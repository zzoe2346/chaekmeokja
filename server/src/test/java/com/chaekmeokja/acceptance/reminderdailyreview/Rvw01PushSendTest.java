package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns;
import com.chaekmeokja.acceptance.support.FakeApns.Jwt;
import com.chaekmeokja.acceptance.support.FakeApns.Request;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;

/**
 * RVW-01 알림을 켠 사용자는 정한 현지 시각에 푸시를 받는다(ADR 0026). 대상은 오늘 행이 {@code pending}이고 알림을 켰고 문장이 살아 있고, 지금이 [정한 시각, 정한 시각 + 1시간) 안인 사용자다.
 * <p>
 * 사용자는 서울, 알림 21:00으로 시작한다. 판정은 이 테스트가 등록한 기기 토큰 경로로 거른다(다른 테스트의 사용자도 같은 시각에 받는다).
 */
class Rvw01PushSendTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-01 V17 알림 켬, 기기 1대, 20:59 tick → 가짜 APNs 요청 0 / 21:00 → 1번, 경로 /3/device/<토큰>, 헤더 apns-topic·apns-push-type: alert·apns-priority: 10·apns-collapse-id: <reviewId>, apns-expiration = 22:00 KST epoch 초 / 21:01 다시 tick → 더 안 감, 행 sent, push_sent_at 있음")
    void sendsOnceAtTheChosenLocalTime() {
        LocalDate day = LocalDate.parse("2026-11-10");
        Reader reader = reader(day, "정한 시각에 오는 문장");

        tickAtKst("2026-11-10T20:59");
        assertThat(apns().requests(reader.token())).isEmpty();

        tickAtKst("2026-11-10T21:00");
        List<Request> sent = apns().requests(reader.token());
        assertThat(sent).hasSize(1);
        Request request = sent.get(0);
        String reviewId = push.push(reader.user().id(), day).reviewId();
        assertThat(request.path()).isEqualTo("/3/device/" + reader.token());
        assertThat(request.header("apns-topic")).isEqualTo(FakeApns.TOPIC);
        assertThat(request.header("apns-push-type")).isEqualTo("alert");
        assertThat(request.header("apns-priority")).isEqualTo("10");
        assertThat(request.header("apns-collapse-id")).isEqualTo(reviewId);
        assertThat(request.header("apns-expiration"))
                .isEqualTo(String.valueOf(Instant.parse("2026-11-10T13:00:00Z").getEpochSecond()));

        tickAtKst("2026-11-10T21:01");
        assertThat(apns().requests(reader.token())).hasSize(1);
        PushRows.Push row = push.push(reader.user().id(), day);
        assertThat(row.status()).isEqualTo("sent");
        assertThat(row.sentAt()).isNotNull();
    }

    /*
     * 인증 토큰은 서버 안에 50분 동안 재사용되고 시계는 테스트마다 처음으로 돌아간다. 다른 테스트가 같은 날 토큰을 만들지 않도록
     * 다른 테스트가 쓰지 않는 날짜(2027-06-01)를 쓴다.
     */
    @Test
    @DisplayName(
            "RVW-01 V18 인증 헤더 → ES256 JWT, kid = key-id, iss = team-id, 가짜 서버가 테스트 공개키로 서명 확인 통과 / 대조: 10분 뒤 다른 사용자에게 보냄 → 같은 토큰 / 51분 뒤 다른 사용자에게 보냄 → 새 토큰(iat 다름)")
    void signsWithEs256AndReusesTheTokenForFiftyMinutes() {
        LocalDate day = LocalDate.parse("2027-06-01");
        Map<String, Object> off = Map.of("reviewEnabled", false, "reviewTime", "21:00", "timeZone", "Asia/Seoul");
        Reader first = reader(day, "첫 사용자의 문장");
        Reader tenMinutes = reader(day, SEOUL, off, "10분 뒤 사용자의 문장", 1);
        Reader fiftyOne = reader(day, SEOUL, off, "51분 뒤 사용자의 문장", 1);

        tickAtKst("2027-06-01T21:00");
        assertThat(apns().requests(first.token())).hasSize(1);
        Jwt firstJwt = apns().requests(first.token()).get(0).jwt();
        assertThat(firstJwt.verified()).isTrue();
        assertThat(firstJwt.alg()).isEqualTo("ES256");
        assertThat(firstJwt.kid()).isEqualTo(FakeApns.KEY_ID);
        assertThat(firstJwt.iss()).isEqualTo(FakeApns.TEAM_ID);
        assertThat(firstJwt.iat()).isPositive();

        clock().set(kst("2027-06-01T21:10"));
        ReminderSetup.settings(refreshed(tenMinutes.user()), Map.of("reviewEnabled", true));
        tickAtKst("2027-06-01T21:10");
        assertThat(apns().requests(tenMinutes.token())).hasSize(1);
        Jwt tenMinutesJwt = apns().requests(tenMinutes.token()).get(0).jwt();
        assertThat(tenMinutesJwt.verified()).isTrue();
        assertThat(tenMinutesJwt.raw()).isEqualTo(firstJwt.raw());

        clock().set(kst("2027-06-01T21:51"));
        ReminderSetup.settings(refreshed(fiftyOne.user()), Map.of("reviewEnabled", true));
        tickAtKst("2027-06-01T21:51");
        assertThat(apns().requests(fiftyOne.token())).hasSize(1);
        Jwt fiftyOneJwt = apns().requests(fiftyOne.token()).get(0).jwt();
        assertThat(fiftyOneJwt.verified()).isTrue();
        assertThat(fiftyOneJwt.kid()).isEqualTo(FakeApns.KEY_ID);
        assertThat(fiftyOneJwt.iss()).isEqualTo(FakeApns.TEAM_ID);
        assertThat(fiftyOneJwt.raw()).isNotEqualTo(firstJwt.raw());
        assertThat(fiftyOneJwt.iat()).isNotEqualTo(firstJwt.iat());
    }

    @Test
    @DisplayName("RVW-01 V19 알림 끈 사용자 21:00 tick → 요청 0, 행 pending / 21:30에 켬 → 다음 tick에 1번")
    void sendsAfterTurningOnWithinTheWindow() {
        LocalDate day = LocalDate.parse("2026-11-11");
        Reader reader = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", false, "reviewTime", "21:00", "timeZone", "Asia/Seoul"),
                "알림 끈 사용자의 문장",
                1);

        tickAtKst("2026-11-11T21:00");
        assertThat(apns().requests(reader.token())).isEmpty();
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("pending");

        clock().set(kst("2026-11-11T21:30"));
        ReminderSetup.settings(refreshed(reader.user()), Map.of("reviewEnabled", true));
        tickAtKst("2026-11-11T21:31");
        assertThat(apns().requests(reader.token())).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 P-RVW-04 V20 서버가 21:00~22:00 동안 tick을 안 함, 22:00에 tick → 요청 0, 행 pending / 대조: 21:59 → 1번")
    void doesNotSendAfterTheLateLimit() {
        LocalDate day = LocalDate.parse("2026-11-12");
        Reader reader = reader(day, "늦은 발송 한도의 문장");

        tickAtKst("2026-11-12T22:00");
        assertThat(apns().requests(reader.token())).isEmpty();
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("pending");

        // 대조: 다음 날 한도 바로 앞
        tickAtKst("2026-11-13T21:59");
        assertThat(apns().requests(reader.token())).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 V21 reviewTime 08:30 사용자 → 08:30에 보냄, 21:00에는 안 보냄")
    void sendsAtTheUsersOwnTime() {
        LocalDate day = LocalDate.parse("2026-11-14");
        Reader reader = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", true, "reviewTime", "08:30", "timeZone", "Asia/Seoul"),
                "아침 알림의 문장",
                1);

        tickAtKst("2026-11-14T08:29");
        assertThat(apns().requests(reader.token())).isEmpty();
        tickAtKst("2026-11-14T08:30");
        assertThat(apns().requests(reader.token())).hasSize(1);

        // 다음 날 행은 pending이지만 21:00은 정한 시각이 아니다
        tickAtKst("2026-11-15T21:00");
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), LocalDate.parse("2026-11-15")).status())
                .isEqualTo("pending");
    }

    @Test
    @DisplayName("RVW-01 V22 문장 없는 사용자(null 행) 21:00 → 요청 0 / 오늘 문장을 지운 사용자 → 요청 0")
    void doesNotSendWithoutTodaysSentence() {
        LocalDate day = LocalDate.parse("2026-11-16");
        Reader empty = reader(
                day, SEOUL, Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul"), null, 1);
        Reader deleted = reader(day, "오늘 지울 문장");
        Reader control = reader(day, "대조 사용자의 문장");

        tickAtKst("2026-11-16T20:00");
        assertThat(rows.rows(empty.user().id()))
                .extracting(ReminderRows.Row::highlightId)
                .containsExactly((String) null);
        assertThat(rows.rows(deleted.user().id()))
                .extracting(ReminderRows.Row::highlightId)
                .containsExactly(deleted.highlightId());
        ReminderSetup.deleteHighlight(refreshed(deleted.user()), deleted.highlightId());

        tickAtKst("2026-11-16T21:00");
        assertThat(apns().requests(empty.token())).isEmpty();
        assertThat(apns().requests(deleted.token())).isEmpty();
        // 대조: 문장이 있는 사용자는 같은 tick에 받는다
        assertThat(apns().requests(control.token())).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 V23 기기 0대 → 요청 0, 행 no_device / 대조: 기기 2대 → 요청 2번, sent")
    void marksNoDeviceAndSendsToEveryDevice() {
        LocalDate day = LocalDate.parse("2026-11-17");
        Reader noDevice = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul"),
                "기기 없는 사용자의 문장",
                0);
        Reader twoDevices = reader(day, "기기 두 대 사용자의 문장");
        String secondToken = FakeApns.newToken();
        registerDevice(twoDevices.user(), secondToken);

        tickAtKst("2026-11-17T21:00");

        assertThat(push.push(noDevice.user().id(), day).status()).isEqualTo("no_device");
        assertThat(apns().requests(twoDevices.token())).hasSize(1);
        assertThat(apns().requests(secondToken)).hasSize(1);
        assertThat(push.push(twoDevices.user().id(), day).status()).isEqualTo("sent");
    }

    @Test
    @DisplayName("RVW-01 P-RVW-02 V24 같은 날 tick 10번 → 요청은 기기마다 1번")
    void tenTicksSendOncePerDevice() {
        LocalDate day = LocalDate.parse("2026-11-18");
        Reader reader = reader(day, "하루 한 번 오는 문장");
        String secondToken = FakeApns.newToken();
        registerDevice(reader.user(), secondToken);

        for (int minute = 0; minute < 10; minute++) {
            tickAtKst("2026-11-18T21:0" + minute);
        }

        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(apns().requests(secondToken)).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 V48 A와 B가 기기 1대씩, A만 알림 켬 → 요청은 A의 토큰 경로로만 1번, B의 토큰 경로 0번")
    void sendsOnlyToTheUserWhoTurnedOn() {
        LocalDate day = LocalDate.parse("2026-11-19");
        Reader a = reader(day, "A의 문장");
        Reader b = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", false, "reviewTime", "21:00", "timeZone", "Asia/Seoul"),
                "B의 문장",
                1);

        tickAtKst("2026-11-19T21:00");

        assertThat(apns().requests(a.token())).hasSize(1);
        assertThat(apns().requests(b.token())).isEmpty();
    }

    /*
     * 계정을 지우면 기기 행도 지워진다(SET-05). "기기가 없어서 0번"이 아니라 "지운 계정이라 0번"을 보려고, 지운 뒤 그 계정에 기기 행을 DB로 넣는다.
     */
    @Test
    @DisplayName("RVW-01 V40 계정을 지운 사용자 → tick 뒤 새 행 없음, 요청 0 / 대조: 다른 사용자는 그대로 받음")
    void deletedAccountGetsNoRowAndNoPush() {
        LocalDate day = LocalDate.parse("2026-11-20");
        Reader deleted = reader(day, "지운 계정의 문장");
        deleteAccount(deleted.user());
        String leftToken = FakeApns.newToken();
        push.insertDevice(deleted.user().id(), leftToken, clock().now());
        Reader control = reader(day, "남은 계정의 문장");

        tickAtKst("2026-11-20T21:00");

        assertThat(push.reviewCount(deleted.user().id())).isZero();
        assertThat(apns().requests(List.of(deleted.token(), leftToken))).isEmpty();
        assertThat(apns().requests(control.token())).hasSize(1);
    }

    /*
     * 한 사용자의 처리만 실패하게 하려고, 가운데 사용자의 기기 행을 DB로 넣고 푸시 토큰에 공백을 둔다. 서버는 토큰을 주소 경로
     * ({@code /3/device/<token>})에 넣으므로 그 사용자를 보낼 때 주소를 만들지 못한다. 가입 순서대로 사용자 내부 id가 커지므로 실패하는 사용자가
     * 둘 사이에서 처리된다.
     */
    @Test
    @DisplayName("RVW-01 V41 사용자 3명 중 한 명의 처리에서 예외 → 나머지 둘은 행과 푸시가 생김")
    void oneUsersFailureDoesNotStopTheOthers() {
        LocalDate day = LocalDate.parse("2026-11-21");
        Reader before = reader(day, "앞 사용자의 문장");
        Reader failing = reader(
                day,
                SEOUL,
                Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul"),
                "실패하는 사용자의 문장",
                0);
        push.insertDevice(failing.user().id(), "not a token " + FakeApns.newToken(), clock().now());
        Reader after = reader(day, "뒤 사용자의 문장");

        tickAtKst("2026-11-21T21:00");

        assertThat(rows.rows(before.user().id()))
                .extracting(ReminderRows.Row::highlightId)
                .containsExactly(before.highlightId());
        assertThat(rows.rows(after.user().id()))
                .extracting(ReminderRows.Row::highlightId)
                .containsExactly(after.highlightId());
        assertThat(apns().requests(before.token())).hasSize(1);
        assertThat(apns().requests(after.token())).hasSize(1);
    }

    private static void deleteAccount(TestUser user) {
        user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("confirm", "DELETE"))
                .exchange()
                .expectStatus()
                .isAccepted();
    }
}
