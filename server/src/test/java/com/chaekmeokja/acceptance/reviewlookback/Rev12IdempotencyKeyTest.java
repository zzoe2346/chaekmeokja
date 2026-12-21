package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * 같은 {@code Idempotency-Key}로 완료를 다시 보낼 때의 장부(ADR 0010).
 * <p>
 * 마친 세션에는 키와 상관없이 같은 응답을 다시 만들어 준다(V32). 그래서 "같은 키로 다시 → 200 같은 본문"만으로는 장부가 없어도
 * 통과한다. 테스트마다 장부가 있어야만 맞는 것(422 {@code IDEMPOTENCY_KEY_REUSED}, 409 {@code IDEMPOTENCY_IN_PROGRESS},
 * 장부 줄의 {@code created_at}·{@code status})을 함께 본다. 장부 줄은 {@link IdempotencyRows}로 DB에서 본다.
 * <p>
 * 동시 요청은 {@link Concurrently}로 보낸다. 같은 사용자·엔드포인트·키의 장부 줄 하나를 다섯 요청이 함께 넣으려는 조합이다.
 */
class Rev12IdempotencyKeyTest extends AcceptanceTest {

    private static final int ROUNDS = 10;

    private static final int THREADS = 5;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-12 ADR 0010 V31 같은 키로 다시 → 200, 같은 본문, highlights 행 수 그대로 / 같은 키, 다른 세션 → 422 IDEMPOTENCY_KEY_REUSED")
    void sameKeyAgainAndOnOtherSession() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, worker, "같은 키로 두 번 마칠 책");
        Reviewing other = CompleteSetup.standard(user, worker, "같은 키를 빌려 쓸 책");
        String key = UUID.randomUUID().toString();

        JsonNode first = expectJson(CompleteRequests.completeWithKey(user, s.sessionId(), key), 200);
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);

        JsonNode again = expectJson(CompleteRequests.completeWithKey(user, s.sessionId(), key), 200);
        assertThat(again).isEqualTo(first);
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);

        expectError(CompleteRequests.completeWithKey(user, other.sessionId(), key), 422, "IDEMPOTENCY_KEY_REUSED");
        assertThat(rows.countOfSession(other.sessionId())).isZero();
        assertThat(rows.sessionStatus(other.sessionId())).isEqualTo("reviewing");
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);
    }

    @Test
    @DisplayName(
            "REV-12 V33 같은 키로 23시간 뒤 → 저장한 응답, 장부 줄의 created_at 그대로 / 25시간 뒤 → 200 같은 본문, 장부 줄의 created_at이 새 시각(덮어씀)")
    void storedResponseExpiresAfterTtl() {
        TestUser user = signUp();
        IdempotencyRows ledger = new IdempotencyRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "하루 지나 다시 마칠 책");
        String key = UUID.randomUUID().toString();
        Instant firstAt = clock().now();

        JsonNode first = expectJson(CompleteRequests.completeWithKey(user, s.sessionId(), key), 200);
        assertThat(ledger.of(user.id(), key))
                .extracting(IdempotencyRows.Row::createdAt)
                .containsExactly(firstAt);

        clock().advance(Duration.ofHours(23));
        TestUser after23h = refreshed(user);
        JsonNode at23h = expectJson(CompleteRequests.completeWithKey(after23h, s.sessionId(), key), 200);
        assertThat(at23h).isEqualTo(first);
        assertThat(ledger.of(user.id(), key))
                .extracting(IdempotencyRows.Row::createdAt)
                .containsExactly(firstAt);

        clock().advance(Duration.ofHours(2));
        TestUser after25h = refreshed(after23h);
        Instant overwrittenAt = clock().now();
        JsonNode at25h = expectJson(CompleteRequests.completeWithKey(after25h, s.sessionId(), key), 200);
        assertThat(at25h).isEqualTo(first);
        assertThat(ledger.of(user.id(), key))
                .extracting(IdempotencyRows.Row::createdAt)
                .containsExactly(overwrittenAt);
        assertThat(overwrittenAt).isEqualTo(firstAt.plus(Duration.ofHours(25)));
    }

    @Test
    @DisplayName(
            "REV-12 V34 같은 키로 동시에 다섯 번 × 10회 → 각 응답은 200이거나 409 IDEMPOTENCY_IN_PROGRESS, 200들은 같은 본문, confirmed 행은 한 번 몫")
    void concurrentCompletionsWithSameKey() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);
        IdempotencyRows ledger = new IdempotencyRows(dataSource);

        for (int round = 0; round < ROUNDS; round++) {
            Reviewing s = CompleteSetup.standard(user, worker, "같은 키로 겹쳐 마칠 책 " + round);
            String key = UUID.randomUUID().toString();

            List<ApiResponse> responses = Concurrently.run(
                    THREADS, i -> ApiResponse.of(CompleteRequests.completeWithKey(user, s.sessionId(), key)));

            String at = "회차 " + round;
            for (ApiResponse r : responses) {
                if (r.status() != 200) {
                    assertThat(r.status()).as(at + " 200이 아닌 응답의 상태").isEqualTo(409);
                    assertThat(r.body().path("code").asString())
                            .as(at + " 409의 code")
                            .isEqualTo("IDEMPOTENCY_IN_PROGRESS");
                }
            }
            List<JsonNode> okBodies = responses.stream()
                    .filter(r -> r.status() == 200)
                    .map(ApiResponse::body)
                    .toList();
            assertThat(okBodies).as(at + " 200 응답").isNotEmpty();
            assertThat(okBodies.stream().distinct().toList()).as(at + " 200 본문").hasSize(1);
            // 표준 사진은 draft 없이 확정 2개(V22)
            assertThat(rows.ofPhoto(s.photoId(), "confirmed"))
                    .as(at + " confirmed 행")
                    .hasSize(2);
            assertThat(CompleteRequests.highlightIds(okBodies.get(0)))
                    .as(at + " highlightIds가 confirmed 행")
                    .containsExactlyInAnyOrderElementsOf(rows.ofPhoto(s.photoId(), "confirmed").stream()
                            .map(HighlightRows.Row::publicId)
                            .toList());
            assertThat(ledger.of(user.id(), key))
                    .extracting(IdempotencyRows.Row::status)
                    .as(at + " 장부 줄")
                    .containsExactly("done");
        }
    }

    @Test
    @DisplayName("REV-12 V35 장부에 processing 줄을 넣어 둔 키로 완료 → 409 IDEMPOTENCY_IN_PROGRESS, highlights 행 0 / 다른 키 → 200")
    void processingKeyIsInProgress() {
        TestUser user = signUp();
        HighlightRows rows = new HighlightRows(dataSource);
        IdempotencyRows ledger = new IdempotencyRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "처리 중인 키로 마칠 책");
        String busyKey = UUID.randomUUID().toString();
        ledger.insertProcessing(user.id(), busyKey, clock().now(), clock().now().plus(Duration.ofHours(24)));

        expectError(CompleteRequests.completeWithKey(user, s.sessionId(), busyKey), 409, "IDEMPOTENCY_IN_PROGRESS");
        assertThat(rows.countOfSession(s.sessionId())).isZero();
        assertThat(rows.sessionStatus(s.sessionId())).isEqualTo("reviewing");

        expectJson(
                CompleteRequests.completeWithKey(
                        user, s.sessionId(), UUID.randomUUID().toString()),
                200);
        assertThat(rows.countOfSession(s.sessionId())).isEqualTo(4);
    }

    @Test
    @DisplayName("REV-12 V36 사용자 A가 쓴 키를 사용자 B가 자기 세션 완료에 → 200, B의 문장은 B의 세션 것, A의 장부 줄 그대로")
    void keyIsSeparatePerUser() {
        TestUser a = signUp();
        TestUser b = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);
        IdempotencyRows ledger = new IdempotencyRows(dataSource);
        Reviewing sa = CompleteSetup.standard(a, worker, "A가 마칠 책");
        Reviewing sb = CompleteSetup.standard(b, worker, "B가 마칠 책");
        String key = UUID.randomUUID().toString();

        JsonNode ofA = expectJson(CompleteRequests.completeWithKey(a, sa.sessionId(), key), 200);
        List<IdempotencyRows.Row> rowOfA = ledger.of(a.id(), key);
        assertThat(rowOfA).extracting(IdempotencyRows.Row::status).containsExactly("done");

        clock().advance(Duration.ofMinutes(1));
        JsonNode ofB = expectJson(CompleteRequests.completeWithKey(b, sb.sessionId(), key), 200);

        assertThat(CompleteRequests.highlightIds(ofB))
                .containsExactlyInAnyOrderElementsOf(rows.ofPhoto(sb.photoId(), "confirmed").stream()
                        .map(HighlightRows.Row::publicId)
                        .toList());
        assertThat(CompleteRequests.highlightIds(ofB)).doesNotContainAnyElementsOf(CompleteRequests.highlightIds(ofA));
        assertThat(rows.sessionStatus(sb.sessionId())).isEqualTo("done");
        assertThat(ledger.of(a.id(), key)).isEqualTo(rowOfA);
    }

    @Test
    @DisplayName("REV-12 V38 409 REVIEW_NOT_READY를 받은 키로 분석이 끝난 뒤 다시 → 200(실패는 장부에 남지 않음), 장부 줄 done")
    void notReadyFailureIsNotStored() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);
        IdempotencyRows ledger = new IdempotencyRows(dataSource);
        String sessionId = MoreSessions.startSession(user, "분석이 늦은 사진이 있는 책");
        String ready = ReviewSetup.registerPhoto(user, sessionId, 1);
        String analyzing = ReviewSetup.registerPhoto(user, sessionId, 2);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(ready);
        worker.status(analyzing, "queued");
        String key = UUID.randomUUID().toString();

        expectError(CompleteRequests.completeWithKey(user, sessionId, key), 409, "REVIEW_NOT_READY");
        assertThat(ledger.of(user.id(), key)).isEmpty();

        worker.standardPhoto(analyzing);
        JsonNode done = expectJson(CompleteRequests.completeWithKey(user, sessionId, key), 200);

        assertThat(done.get("savedCount").asInt()).isEqualTo(4);
        assertThat(rows.sessionStatus(sessionId)).isEqualTo("done");
        assertThat(ledger.of(user.id(), key))
                .extracting(IdempotencyRows.Row::status)
                .containsExactly("done");
    }
}
