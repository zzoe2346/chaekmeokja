package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.ApnsKeylessTest;
import com.chaekmeokja.acceptance.support.FakeApns;
import com.chaekmeokja.acceptance.support.LogCapture;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.core.env.Environment;
import org.springframework.http.MediaType;

/**
 * RVW-01 APNs 키가 비면 서버는 뜨고, 푸시를 실제로 보내지 않고 보낸 셈으로 친다(ADR 0026 "흉내"). 키는 {@link ApnsKeylessTest}가 비운다. 이 바탕은 V39와 컨텍스트를 함께 써서 APNs 주소도 비어 있다.
 * 서버가 그래도 보내려 하면 빈 키로 서명하지 못해 행이 sent가 되지 않는다.
 * <p>
 * 바탕이 달라 {@link ReminderPushTest}의 준비를 쓸 수 없어 같은 순서(전날 12:00 가입, 설정, 문장 하나, 기기 하나)를 여기에 둔다.
 */
class Rvw01PushKeylessTest extends ApnsKeylessTest {

    private static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    @Autowired
    private Environment environment;

    @Test
    @DisplayName("RVW-01 V38 APNs 키가 빈 설정으로 띄움 → 서버가 뜨고, 21:00 tick 뒤 행 sent, 가짜 APNs 요청 0, 로그에 reviewId만")
    void keylessServerCountsPushAsSentWithoutSending() {
        // 준비: 이 컨텍스트는 키가 비어 있다
        assertThat(environment.getProperty("chaekmeokja.push.apns.team-id")).isEmpty();
        assertThat(environment.getProperty("chaekmeokja.push.apns.key-id")).isEmpty();
        assertThat(environment.getProperty("chaekmeokja.push.apns.private-key")).isEmpty();
        ReminderRows rows = new ReminderRows(dataSource);
        PushRows push = new PushRows(dataSource);
        WorkerResults worker = new WorkerResults(dataSource);
        ReminderTicks ticks = new ReminderTicks(context);
        LocalDate day = LocalDate.parse("2026-12-18");
        String text = "키 없는 서버에서도 보낸 셈인 문장";
        clock().set(LocalDateTime.parse("2026-12-17T12:00").atZone(SEOUL).toInstant());
        TestUser user = signUp();
        ReminderSetup.startSettings(user);
        String bookId = ReminderSetup.addBook(user, "키 없는 푸시 책");
        String sessionId = ReminderSetup.leave(user, worker, bookId, text);
        rows.confirmed(sessionId, text);
        String token = FakeApns.newToken();
        registerDevice(user, token);

        String logs;
        try (LogCapture capture = LogCapture.start()) {
            clock().set(LocalDateTime.parse("2026-12-18T21:00").atZone(SEOUL).toInstant());
            ticks.tick();
            // 준비: 모으기가 도는지 보는 표시
            capture.mark("V38 로그 모으기 표시");
            logs = capture.text();
        }

        PushRows.Push row = push.push(user.id(), day);
        assertThat(row.status()).isEqualTo("sent");
        assertThat(row.sentAt()).isNotNull();
        assertThat(apns().requests(token)).isEmpty();
        assertThat(logs).contains("V38 로그 모으기 표시");
        assertThat(row.reviewId()).startsWith("rv_");
        assertThat(logs).contains(row.reviewId());
        assertThat(logs).doesNotContain(token).doesNotContain(text).doesNotContain("보낸 셈인 문장");
    }

    private static void registerDevice(TestUser user, String pushToken) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("platform", "ios");
        body.put("pushToken", pushToken);
        body.put("appVersion", "1.0.0");
        user.api()
                .put()
                .uri("/me/devices/{deviceId}", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange()
                .expectStatus()
                .isNoContent();
    }
}
