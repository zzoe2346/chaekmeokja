package com.chaekmeokja.acceptance.reminderdailyreview;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.FakeApns;
import com.chaekmeokja.acceptance.support.FakeApns.Hold;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.locks.LockSupport;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/**
 * RVW-01 한 행은 최대 한 번 보낸다( 선점, ADR 0026, 위험: 중복).
 * 보내기 전에 {@code pending → sending}을 조건부 UPDATE로 선점해 커밋하고, 트랜잭션 밖에서 APNs를 부른다. 결과는 기기들을 모아 정한다.
 * <p>
 * 겹침은 가짜 APNs가 이 테스트 토큰의 첫 요청을 붙잡은 동안({@link FakeApns#hold}) 다른 {@code tick}을 돌려 만든다.
 */
class Rvw01PushOnceTest extends ReminderPushTest {

    private static final Duration ARRIVAL = Duration.ofSeconds(10);

    @Test
    @DisplayName("RVW-01 V25 21:00에 tick 둘을 동시에(서버 두 대 흉내) → 기기마다 요청 1번, push_attempts 1")
    void twoTicksAtOnceSendOnce() {
        LocalDate day = LocalDate.parse("2026-11-22");
        Reader reader = reader(day, "두 서버가 함께 보는 문장");
        clock().set(kst("2026-11-22T21:00"));
        Hold hold = apns().hold(reader.token());

        CompletableFuture<List<Integer>> both = CompletableFuture.supplyAsync(() -> Concurrently.run(2, i -> {
            ticks.tick();
            return i;
        }));
        boolean arrived = hold.awaitArrived(ARRIVAL);
        // 다른 tick이 이 사용자에 닿을 틈을 준다. 두 번째 요청이 오면 바로 넘어간다
        Instant until = Instant.now().plusMillis(1500);
        while (arrived && hold.arrived() < 2 && Instant.now().isBefore(until)) {
            LockSupport.parkNanos(Duration.ofMillis(20).toNanos());
        }
        hold.release();
        both.orTimeout(60, TimeUnit.SECONDS).join();

        assertThat(arrived).isTrue();
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), day).attempts()).isEqualTo(1);
    }

    @Test
    @DisplayName("RVW-01 V26 가짜 APNs가 늦게 답하는 동안 다른 tick → 그 행을 다시 집지 않음(요청 1번)")
    void tickWhileApnsIsSlowDoesNotClaimAgain() {
        LocalDate day = LocalDate.parse("2026-11-23");
        Reader reader = reader(day, "늦게 답하는 동안의 문장");
        clock().set(kst("2026-11-23T21:00"));
        Hold hold = apns().hold(reader.token());

        CompletableFuture<Void> first = CompletableFuture.runAsync(ticks::tick);
        boolean arrived = hold.awaitArrived(ARRIVAL);
        // 첫 요청이 붙잡힌 동안 두 번째 tick을 끝까지 돌린다
        ticks.tick();
        hold.release();
        first.orTimeout(60, TimeUnit.SECONDS).join();

        assertThat(arrived).isTrue();
        assertThat(apns().requests(reader.token())).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 V27 선점 뒤 보내기 전에 죽은 것처럼 행을 sending으로 둠 → 뒤의 tick은 보내지 않음(최대 한 번)")
    void sendingRowIsNeverSentAgain() {
        LocalDate day = LocalDate.parse("2026-11-24");
        Reader crashed = reader(day, "보내기 전에 멈춘 문장");
        Reader control = reader(day, "대조 사용자의 문장");

        tickAtKst("2026-11-24T20:59");
        push.markSending(crashed.user().id(), day, kst("2026-11-24T21:00"));

        tickAtKst("2026-11-24T21:00");
        tickAtKst("2026-11-24T21:01");

        assertThat(apns().requests(crashed.token())).isEmpty();
        assertThat(push.push(crashed.user().id(), day).status()).isEqualTo("sending");
        // 대조: pending인 사용자는 같은 tick에 받는다
        assertThat(apns().requests(control.token())).hasSize(1);
    }

    @Test
    @DisplayName("RVW-01 V31 403 InvalidProviderToken → failed, 기기 행은 남음")
    void invalidProviderTokenFails() {
        LocalDate day = LocalDate.parse("2026-11-25");
        Reader reader = reader(day, "인증이 거절된 문장");
        apns().respond(reader.token(), 403, "InvalidProviderToken");

        tickAtKst("2026-11-25T21:00");

        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("failed");
        assertThat(push.deviceExists(reader.deviceId())).isTrue();
    }

    @Test
    @DisplayName("RVW-01 P-RVW-05 V51 기기 2대, 한 대 200 + 한 대 503 → sent, 요청 합 2번, 다음 tick 요청 0")
    void oneDeviceSucceededIsSent() {
        LocalDate day = LocalDate.parse("2026-11-26");
        Reader reader = reader(day, "한 대만 받은 문장");
        String failingToken = FakeApns.newToken();
        registerDevice(reader.user(), failingToken);
        apns().respond(failingToken, 503, "ServiceUnavailable");
        List<String> tokens = List.of(reader.token(), failingToken);

        tickAtKst("2026-11-26T21:00");
        assertThat(apns().requests(tokens)).hasSize(2);
        assertThat(apns().requests(reader.token())).hasSize(1);
        assertThat(push.push(reader.user().id(), day).status()).isEqualTo("sent");

        tickAtKst("2026-11-26T21:01");
        assertThat(apns().requests(tokens)).hasSize(2);
    }
}
