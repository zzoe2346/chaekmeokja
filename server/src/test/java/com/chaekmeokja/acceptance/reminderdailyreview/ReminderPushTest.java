package com.chaekmeokja.acceptance.reminderdailyreview;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.FakeApns;
import com.chaekmeokja.acceptance.support.ReminderTicks;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.ZoneId;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.context.ApplicationContext;
import org.springframework.http.MediaType;

/**
 * 복습 푸시 테스트의 바탕( 머리말). 준비만 모았다.
 * <ul>
 * <li>{@link #reader}: 그날 전날 12:00(현지)에 가입해 설정을 바꾸고 문장 하나와 기기 하나를 남긴 사용자. 오늘 남긴 문장은 다음 날부터 후보라
 * 전날에 남긴다</li>
 * <li>기기는 {@code PUT /me/devices/{deviceId}}로 등록하고, 토큰은 테스트마다 새 값({@link FakeApns#newToken()})이다. 예약 작업은 모든 사용자를
 * 돌므로 다른 테스트의 사용자도 같은 시각에 푸시를 받는다. 판정은 이 토큰 경로로 거른다</li>
 * </ul>
 * 예약 작업은 토큰 없이 돈다. 시계를 1시간 넘게 옮긴 뒤 API를 부를 때만 {@code refreshed(user)}로 갈아 끼운다.
 */
abstract class ReminderPushTest extends AcceptanceTest {

    static final ZoneId SEOUL = ZoneId.of("Asia/Seoul");

    static final ZoneId NEW_YORK = ZoneId.of("America/New_York");

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ApplicationContext context;

    ReminderRows rows;

    TodayReviewRows reviews;

    PushRows push;

    WorkerResults worker;

    ReminderTicks ticks;

    @BeforeEach
    void setUpPushRows() {
        rows = new ReminderRows(dataSource);
        reviews = new TodayReviewRows(dataSource);
        push = new PushRows(dataSource);
        worker = new WorkerResults(dataSource);
        ticks = new ReminderTicks(context);
    }

    /** 준비가 끝난 사용자. {@code user}의 토큰은 만든 시각 것이다 */
    record Reader(TestUser user, String highlightId, String sessionId, String deviceId, String token) {}

    /** 서울, 알림 켬, 21:00 사용자. {@code day} 전날 12:00 KST에 문장 하나와 기기 하나를 남긴다 */
    final Reader reader(LocalDate day, String text) {
        return reader(
                day, SEOUL, Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "Asia/Seoul"), text, 1);
    }

    /**
     * {@code day} 전날 12:00({@code zone} 현지)에 가입해 이 설정으로 바꾸고 문장 하나({@code text}, null이면 없음)와 기기
     * {@code devices}대를 남긴 사용자. 기기가 여러 대면 {@code deviceId}·{@code token}은 첫 기기 것이다
     */
    final Reader reader(LocalDate day, ZoneId zone, Map<String, Object> settings, String text, int devices) {
        clock().set(day.minusDays(1).atTime(12, 0).atZone(zone).toInstant());
        TestUser user = signUp();
        ReminderSetup.settings(user, settings);
        String highlightId = null;
        String sessionId = null;
        if (text != null) {
            String bookId = ReminderSetup.addBook(user, "복습 푸시 책");
            sessionId = ReminderSetup.leave(user, worker, bookId, text);
            highlightId = rows.confirmed(sessionId, text);
        }
        String deviceId = null;
        String token = null;
        for (int i = 0; i < devices; i++) {
            String t = FakeApns.newToken();
            String d = registerDevice(user, t);
            if (i == 0) {
                deviceId = d;
                token = t;
            }
        }
        return new Reader(user, highlightId, sessionId, deviceId, token);
    }

    /** 이 토큰으로 기기를 하나 더 등록하고 deviceId를 돌려준다 */
    final String registerDevice(TestUser user, String pushToken) {
        String deviceId = UUID.randomUUID().toString();
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("platform", "ios");
        body.put("pushToken", pushToken);
        body.put("appVersion", "1.0.0");
        user.api()
                .put()
                .uri("/me/devices/{deviceId}", deviceId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange()
                .expectStatus()
                .isNoContent();
        return deviceId;
    }

    /** 시계를 이 서울 현지 시각으로 옮기고 예약 작업을 한 번 돌린다 */
    final void tickAtKst(String localDateTime) {
        clock().set(kst(localDateTime));
        ticks.tick();
    }

    /** 시계를 이 시각으로 옮기고 예약 작업을 한 번 돌린다 */
    final void tickAt(Instant instant) {
        clock().set(instant);
        ticks.tick();
    }

    static Instant kst(String localDateTime) {
        return LocalDateTime.parse(localDateTime).atZone(SEOUL).toInstant();
    }
}
