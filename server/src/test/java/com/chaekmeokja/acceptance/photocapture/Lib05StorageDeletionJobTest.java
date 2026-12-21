package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.PhotoStorageContainer;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import java.util.UUID;
import javax.sql.DataSource;
import org.awaitility.Awaitility;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.scheduling.annotation.ScheduledAnnotationBeanPostProcessor;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;

/**
 * LIB-05 파일 지우기 예약 작업이 {@code storage_deletions}의 줄을 집어 저장소에서 지우고 줄을 지운다. 저장소에 없는 키도
 * 지우기가 성공이라 줄이 사라진다.
 * <p>
 * 짧은 주기(1초)는 이 클래스에만 준다. DB는 모든 스프링 컨텍스트가 함께 쓰므로, 1초 작업이 다른 테스트 동안 살아 있으면
 * "키가 storage_deletions에 있음"을 보는 테스트(REV-08 V16, LIB-05 V29)의 줄을 먼저 지워 버린다. 그래서
 * {@code AcceptanceTest}에 넣지 않고, 테스트가 끝나면 이 컨텍스트의 예약 작업만 멈춘다
 * ({@link ScheduledAnnotationBeanPostProcessor#destroy()}). 컨텍스트를 닫지는 않는다({@code @DirtiesContext}로 닫으면
 * 함께 쓰는 PostgreSQL 컨테이너 빈도 내려가 다른 컨텍스트가 모두 끊긴다). 이 설정을 쓰는 클래스는 이것뿐이라 다른 클래스가
 * 이 컨텍스트를 다시 쓰지 않는다.
 * <p>
 * 파일이 지워졌는지는 API로 볼 수 없어 {@link PhotoStorageContainer#exists}로 저장소에 직접 HEAD한다.
 */
@TestPropertySource(properties = "chaekmeokja.policies.storage-deletion-interval=1s")
class Lib05StorageDeletionJobTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    /** 1초 주기 작업이 다 치울 때까지 넉넉히 기다리는 시간. 함께 쓰는 DB에 다른 테스트의 줄이 쌓여 있을 수 있다 */
    private static final Duration WAIT = Duration.ofSeconds(60);

    @Autowired
    private DataSource dataSource;

    @Autowired
    private ScheduledAnnotationBeanPostProcessor scheduling;

    /** 1초 주기 작업이 다른 테스트 동안 돌지 않게 이 컨텍스트의 예약 작업을 멈춘다(클래스 주석) */
    @AfterEach
    void stopScheduledJobs() {
        scheduling.destroy();
    }

    @Test
    @DisplayName("LIB-05 V30 파일 지우기 예약 작업이 돈 뒤(테스트 설정은 짧은 주기) → 저장소에 두 파일 없음, storage_deletions 빔 / 없는 키 줄 → 그래도 지워짐")
    void storageDeletionJobRemovesFilesAndRows() {
        TestUser user = signUp();
        BookDeleteRows rows = new BookDeleteRows(dataSource);

        // 준비: 끝난 세션에 저장소에 올라간 사진 2장(하나는 완료 통보까지 해 queued, 하나는 올리기만 해 registered)
        String bookId = BookRequests.addId(user, "파일까지 지울 책");
        String sessionId = SessionRequests.startId(user, bookId);
        String queuedKey = "photos/" + uploadedPhoto(user, sessionId, 1, true) + ".jpg";
        String registeredKey = "photos/" + uploadedPhoto(user, sessionId, 2, false) + ".jpg";
        expectJson(SessionRequests.end(user, sessionId), 200);
        assertThat(PhotoStorageContainer.exists(queuedKey)).as("지우기 전 저장소에 있음").isTrue();
        assertThat(PhotoStorageContainer.exists(registeredKey))
                .as("지우기 전 저장소에 있음")
                .isTrue();

        // 준비: 저장소에 없는 키의 줄
        String missingKey = "photos/ph_missing" + UUID.randomUUID().toString().replace("-", "") + ".jpg";
        rows.insertDeletion(missingKey);
        assertThat(PhotoStorageContainer.exists(missingKey)).isFalse();
        assertThat(rows.deletionsOf(missingKey)).isEqualTo(1);

        BookRequests.delete(user, bookId).expectStatus().isNoContent();

        Awaitility.await().atMost(WAIT).pollInterval(Duration.ofMillis(200)).untilAsserted(() -> {
            assertThat(rows.deletionsOf(queuedKey)).isZero();
            assertThat(rows.deletionsOf(registeredKey)).isZero();
            assertThat(rows.deletionsOf(missingKey)).isZero();
        });
        assertThat(PhotoStorageContainer.exists(queuedKey)).isFalse();
        assertThat(PhotoStorageContainer.exists(registeredKey)).isFalse();
    }

    /** 등록하고 저장소에 올린 사진의 ID. {@code notify}면 완료 통보까지 해 queued로 만든다 */
    private static String uploadedPhoto(TestUser user, String sessionId, int shotOrder, boolean notify) {
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(shotOrder, BYTE_SIZE)), 201);
        String photoId = registered.get("photoId").asString();
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        if (notify) {
            expectJson(PhotoRequests.uploaded(user, photoId), 202);
        }
        return photoId;
    }
}
