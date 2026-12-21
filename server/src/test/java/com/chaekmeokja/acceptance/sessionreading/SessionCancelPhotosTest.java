package com.chaekmeokja.acceptance.sessionreading;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.fail;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 사진이 있는 열린 세션의 취소. 사진·작업 행이 지워지고 원본 키가 {@code storage_deletions}에 들어간다.
 * <p>
 * 사진·작업 행과 {@code storage_deletions}는 읽는 API가 없어 {@link CancelRows}로 DB에서 본다. 이 클래스는 기본 설정
 * (파일 지우기 5분 주기)으로 돌아 줄이 곧바로 지워지지 않는다. 원본 키는 {@code photos/<photoId>.jpg}다.
 * <p>
 * 동시 요청은 {@link Concurrently}로 보낸다. 사진 등록은 사용자 토큰 잠금을 쓰지 않아 {@code UserTokenQueue}가 맞지 않는다.
 */
class SessionCancelPhotosTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "사진 3장(registered·분석 중 processing·문장 있는 ready)인 열린 세션을 취소하면 → 204, 사진 행·작업 행·문장 행 없음, 세 원본 키가 storage_deletions에 1줄씩, 세션 404 / 남의 열린 세션 사진은 그대로")
    void cancelRemovesPhotosAndJobs() {
        CancelRows rows = new CancelRows(dataSource);
        WorkerResults worker = new WorkerResults(dataSource);
        TestUser user = signUp();
        String sessionId = SessionRequests.startId(user, BookRequests.addId(user, "사진 찍은 책"));
        String registered = CancelRequests.registeredPhoto(user, sessionId, 1);
        String processing = CancelRequests.queuedPhoto(user, sessionId, 2);
        rows.claimJobs(processing);
        String ready = CancelRequests.queuedPhoto(user, sessionId, 3);
        worker.standardPhoto(ready);
        List<Long> processingJobs = rows.jobIdsOfPhoto(processing);
        List<Long> readyJobs = rows.jobIdsOfPhoto(ready);
        long readyImageId = rows.imageIdOf(ready);
        assertThat(processingJobs).hasSize(1);
        assertThat(readyJobs).hasSize(1);
        assertThat(rows.sentenceCountOfImage(readyImageId)).isEqualTo(10);
        assertThat(expectJson(SessionRequests.get(user, sessionId), 200)
                        .get("photoCount")
                        .asInt())
                .isEqualTo(3);

        // 대조: 다른 사용자의 열린 세션 사진(queued)
        TestUser other = signUp();
        String otherSession = SessionRequests.startId(other, BookRequests.addId(other, "남의 책"));
        String otherPhoto = CancelRequests.queuedPhoto(other, otherSession, 1);
        List<Long> otherJobs = rows.jobIdsOfPhoto(otherPhoto);

        CancelRequests.cancel(user, sessionId).expectStatus().isNoContent();

        expectError(SessionRequests.get(user, sessionId), 404, "NOT_FOUND");
        for (String photoId : List.of(registered, processing, ready)) {
            assertThat(rows.photoExists(photoId)).as(photoId).isFalse();
            assertThat(rows.deletionsOf("photos/" + photoId + ".jpg"))
                    .as(photoId)
                    .isEqualTo(1);
        }
        assertThat(rows.photoCountOfUser(user.id())).isZero();
        assertThat(rows.jobCount(processingJobs)).isZero();
        assertThat(rows.jobCount(readyJobs)).isZero();
        assertThat(rows.sentenceCountOfImage(readyImageId)).isZero();

        assertThat(rows.photoStatus(otherPhoto)).isEqualTo("queued");
        assertThat(rows.jobCount(otherJobs)).isEqualTo(1);
        assertThat(rows.deletionsOf("photos/" + otherPhoto + ".jpg")).isZero();
        assertThat(expectJson(SessionRequests.get(other, otherSession), 200)
                        .get("photoCount")
                        .asInt())
                .isEqualTo(1);
    }

    @Test
    @DisplayName("취소한 세션에 사진을 등록하면 → 404 NOT_FOUND, 사진 행 없음 / 취소 전 등록했던 사진의 완료 통보 → 404 NOT_FOUND, 작업 행 없음")
    void registerAfterCancel() {
        CancelRows rows = new CancelRows(dataSource);
        TestUser user = signUp();
        String sessionId = SessionRequests.startId(user, BookRequests.addId(user, "취소 뒤 찍을 책"));
        String photoId = CancelRequests.registeredPhoto(user, sessionId, 1);

        CancelRequests.cancel(user, sessionId).expectStatus().isNoContent();

        expectError(CancelRequests.register(user, sessionId, 2), 404, "NOT_FOUND");
        expectError(CancelRequests.uploaded(user, photoId), 404, "NOT_FOUND");
        assertThat(rows.photoCountOfUser(user.id())).isZero();
        assertThat(rows.jobIdsOfPhoto(photoId)).isEmpty();
    }

    @Test
    @DisplayName(
            "열린 세션 취소와 사진 등록을 동시에 × 10회 → 매번 취소 204이고 (등록 404) 또는 (등록 201이고 그 사진 행 없음, 원본 키 storage_deletions 1줄), 사용자의 사진 행 0개, 세션 404")
    void concurrentCancelAndRegister() {
        CancelRows rows = new CancelRows(dataSource);
        for (int round = 0; round < 10; round++) {
            TestUser user = signUp();
            String sessionId = SessionRequests.startId(user, BookRequests.addId(user, "동시 취소·등록 " + round));

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(CancelRequests.cancel(user, sessionId))
                            : ApiResponse.of(CancelRequests.register(user, sessionId, 1)));
            ApiResponse cancel = responses.get(0);
            ApiResponse register = responses.get(1);

            assertThat(cancel.status()).as("round %d 취소", round).isEqualTo(204);
            if (register.status() == 404) {
                assertThat(register.body().get("code").asString())
                        .as("round %d", round)
                        .isEqualTo("NOT_FOUND");
            } else if (register.status() == 201) {
                String photoId = register.body().get("photoId").asString();
                assertThat(rows.photoExists(photoId))
                        .as("round %d 등록이 먼저면 취소가 그 사진도 지운다", round)
                        .isFalse();
                assertThat(rows.deletionsOf("photos/" + photoId + ".jpg"))
                        .as("round %d", round)
                        .isEqualTo(1);
            } else {
                fail("round %d: 등록 %d는 201도 404도 아니다", round, register.status());
            }
            assertThat(rows.photoCountOfUser(user.id()))
                    .as("round %d 주인 없는 사진 행", round)
                    .isZero();
            expectError(SessionRequests.get(user, sessionId), 404, "NOT_FOUND");
        }
    }
}
