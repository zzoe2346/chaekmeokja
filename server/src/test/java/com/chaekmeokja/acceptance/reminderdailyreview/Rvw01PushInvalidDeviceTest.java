package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.FakeApns;
import java.time.LocalDate;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * RVW-01 APNs가 무효라고 답한 기기는 지운다( 결과, Decisions "무효 토큰").
 * 410 {@code Unregistered}, 400 {@code BadDeviceToken}·{@code DeviceTokenNotForTopic}이면 그 기기 행을 지우고 그 기기는 실패로 센다. 결과는
 * 기기들을 모아 정한다(하나라도 200이면 {@code sent}). 기기 행은 읽는 API가 없어 DB로 본다({@link PushRows#deviceExists}).
 */
class Rvw01PushInvalidDeviceTest extends ReminderPushTest {

    @Test
    @DisplayName(
            "RVW-01 V30 410 Unregistered → 그 기기 행이 지워짐, 행 failed / 기기 2대 중 하나만 410 → 그 기기만 지워지고 sent / 대조: 503 기기 → 지워지지 않음")
    void unregisteredDeviceIsRemoved() {
        LocalDate day = LocalDate.parse("2026-12-06");
        Reader single = reader(day, "앱을 지운 기기의 문장");
        Reader two = reader(day, "기기 두 대 중 하나가 무효인 문장");
        String goneToken = FakeApns.newToken();
        String goneDevice = registerDevice(two.user(), goneToken);
        Reader unavailable = reader(day, "503을 받은 기기의 문장");
        apns().respond(single.token(), 410, "Unregistered");
        apns().respond(goneToken, 410, "Unregistered");
        apns().respond(unavailable.token(), 503, "ServiceUnavailable");

        tickAtKst("2026-12-06T21:00");

        assertThat(apns().requests(single.token())).hasSize(1);
        assertThat(push.deviceExists(single.deviceId())).isFalse();
        assertThat(push.push(single.user().id(), day).status()).isEqualTo("failed");

        assertThat(apns().requests(List.of(two.token(), goneToken))).hasSize(2);
        assertThat(push.deviceExists(goneDevice)).isFalse();
        assertThat(push.deviceExists(two.deviceId())).isTrue();
        assertThat(push.push(two.user().id(), day).status()).isEqualTo("sent");

        // 대조: 503은 기기가 무효라는 뜻이 아니다
        assertThat(apns().requests(unavailable.token())).hasSize(1);
        assertThat(push.deviceExists(unavailable.deviceId())).isTrue();
    }

    @Test
    @DisplayName(
            "RVW-01 V50 400 BadDeviceToken → 그 기기 행만 지워짐 / 400 DeviceTokenNotForTopic → 그 기기 행만 지워짐 / 대조: 같은 사용자의 다른 기기(200) → 남고 sent")
    void badDeviceTokenAndWrongTopicDevicesAreRemoved() {
        LocalDate day = LocalDate.parse("2026-12-07");
        Reader reader = reader(day, "무효 토큰 기기가 섞인 문장");
        String badToken = FakeApns.newToken();
        String badDevice = registerDevice(reader.user(), badToken);
        String wrongTopicToken = FakeApns.newToken();
        String wrongTopicDevice = registerDevice(reader.user(), wrongTopicToken);
        apns().respond(badToken, 400, "BadDeviceToken");
        apns().respond(wrongTopicToken, 400, "DeviceTokenNotForTopic");

        tickAtKst("2026-12-07T21:00");

        assertThat(apns().requests(badToken)).hasSize(1);
        assertThat(apns().requests(wrongTopicToken)).hasSize(1);
        assertThat(push.deviceExists(badDevice)).isFalse();
        assertThat(push.deviceExists(wrongTopicDevice)).isFalse();
        // 대조: 200을 받은 기기는 남는다
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.deviceExists(reader.deviceId())).isTrue();
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("sent");
    }
}
