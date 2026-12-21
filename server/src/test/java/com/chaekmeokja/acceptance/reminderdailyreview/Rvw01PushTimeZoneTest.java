package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Instant;
import java.time.LocalDate;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * RVW-01 정한 시각은 사용자 시간대의 현지 시각이다(위험: 시간).
 * 현지 시각이 서머타임으로 없으면 {@code ZonedDateTime.of}의 규칙대로 뒤로 민다. 시각은 모두 UTC로 적고 옆에 현지 시각을 단다.
 */
class Rvw01PushTimeZoneTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-01 V46 America/New_York, 알림 21:00, 11/10 → UTC 11/11 02:00(현지 21:00)에 1번 / 대조: UTC 11/10 12:00(서울 21:00) → 0번")
    void sendsAtNewYorkLocalTime() {
        LocalDate day = LocalDate.parse("2026-11-10");
        Reader reader = reader(
                day,
                NEW_YORK,
                Map.of("reviewEnabled", true, "reviewTime", "21:00", "timeZone", "America/New_York"),
                "뉴욕 사용자의 문장",
                1);

        tickAt(Instant.parse("2026-11-10T12:00:00Z")); // 서울 21:00, 뉴욕 07:00
        assertThat(apns().requests(reader.token())).isEmpty();

        tickAt(Instant.parse("2026-11-11T02:00:00Z")); // 뉴욕 11/10 21:00
        assertThat(apns().requests(reader.token())).hasSize(1);
    }

    /*
     * 2027-03-14 뉴욕은 02:00 EST에서 03:00 EDT로 건너뛴다. 02:30은 없으므로 ZonedDateTime.of가 03:30 EDT(UTC 07:30)로 민다.
     * 현지 02:30~02:59는 그날 없는 시각이라 03:00~03:29(UTC 07:00~07:29)로 본다.
     */
    @Test
    @DisplayName(
            "RVW-01 V47 America/New_York, 알림 02:30, 서머타임 시작일 2027-03-14 → 현지 02:30~03:29 동안 0번, 03:30에 1번 / 대조: 다음 날 → 02:30에 1번")
    void springForwardPushesTheMissingTimeLater() {
        LocalDate day = LocalDate.parse("2027-03-14");
        Reader reader = reader(
                day,
                NEW_YORK,
                Map.of("reviewEnabled", true, "reviewTime", "02:30", "timeZone", "America/New_York"),
                "서머타임 날의 문장",
                1);

        tickAt(Instant.parse("2027-03-14T06:59:00Z")); // 01:59 EST
        tickAt(Instant.parse("2027-03-14T07:00:00Z")); // 03:00 EDT
        tickAt(Instant.parse("2027-03-14T07:15:00Z")); // 03:15 EDT
        tickAt(Instant.parse("2027-03-14T07:29:00Z")); // 03:29 EDT
        assertThat(apns().requests(reader.token())).isEmpty();

        tickAt(Instant.parse("2027-03-14T07:30:00Z")); // 03:30 EDT
        assertThat(apns().requests(reader.token())).hasSize(1);

        // 대조: 다음 날은 02:30 EDT(UTC 06:30)가 있다
        tickAt(Instant.parse("2027-03-15T06:29:00Z")); // 02:29 EDT
        assertThat(apns().requests(reader.token())).hasSize(1);
        tickAt(Instant.parse("2027-03-15T06:30:00Z")); // 02:30 EDT
        assertThat(apns().requests(reader.token())).hasSize(2);
    }
}
