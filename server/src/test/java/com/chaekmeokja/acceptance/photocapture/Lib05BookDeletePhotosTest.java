package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * LIB-05 책을 지우면 그 책 세션들의 사진·작업 행이 지워지고 사진 키가 {@code storage_deletions}에 들어간다. 열린 세션이 있어
 * 409로 되돌아가면 셋 모두 남는다.
 * <p>
 * 사진·작업 행과 {@code storage_deletions}는 읽는 API가 없어 {@link BookDeleteRows}로 DB에서 본다. 이 클래스는 기본 설정
 * (파일 지우기 5분 주기)으로 돌아 줄이 곧바로 지워지지 않는다.
 */
class Lib05BookDeletePhotosTest extends AcceptanceTest {

    private static final long BYTE_SIZE = 812345;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "LIB-05 V29 사진 2장(하나는 queued)인 끝난 세션의 책 삭제 → 204, 사진 행·작업 행 없음, 두 키가 storage_deletions에 있음 / 열린 세션이 있는 책 → 409 BOOK_HAS_OPEN_SESSION, 사진·작업·storage_deletions 그대로")
    void deleteBookRemovesPhotosAndJobs() {
        TestUser user = signUp();
        BookDeleteRows rows = new BookDeleteRows(dataSource);
        PhotoRows photos = new PhotoRows(dataSource);

        // 준비: 끝난 세션의 책. 사진 1은 queued(작업 행 있음), 사진 2는 registered
        String endedBook = BookRequests.addId(user, "다 읽은 책");
        String endedSession = SessionRequests.startId(user, endedBook);
        String endedQueued = queuedPhoto(user, endedSession, 1);
        String endedRegistered = registeredPhoto(user, endedSession, 2);
        expectJson(SessionRequests.end(user, endedSession), 200);
        List<Long> endedJobs = rows.jobIdsOfPhoto(endedQueued);
        assertThat(endedJobs).hasSize(1);

        // 준비: 열린 세션이 있는 책. 같은 모양으로 사진 2장
        String openBook = BookRequests.addId(user, "읽는 중인 책");
        String openSession = SessionRequests.startId(user, openBook);
        String openQueued = queuedPhoto(user, openSession, 1);
        String openRegistered = registeredPhoto(user, openSession, 2);
        List<Long> openJobs = rows.jobIdsOfPhoto(openQueued);
        assertThat(openJobs).hasSize(1);

        // 열린 세션이 있는 책 → 409, 사진·작업·storage_deletions 그대로
        expectError(BookRequests.delete(user, openBook), 409, "BOOK_HAS_OPEN_SESSION");
        assertThat(photos.status(openQueued)).isEqualTo("queued");
        assertThat(photos.status(openRegistered)).isEqualTo("registered");
        assertThat(rows.jobCount(openJobs)).isEqualTo(1);
        assertThat(rows.deletionsOf("photos/" + openQueued + ".jpg")).isZero();
        assertThat(rows.deletionsOf("photos/" + openRegistered + ".jpg")).isZero();
        assertThat(SessionRequests.photoCount(user, openSession)).isEqualTo(2);

        // 끝난 세션만 있는 책 → 204, 사진·작업 행 없음, 두 키가 storage_deletions에
        BookRequests.delete(user, endedBook).expectStatus().isNoContent();
        assertThat(rows.photoExists(endedQueued)).isFalse();
        assertThat(rows.photoExists(endedRegistered)).isFalse();
        assertThat(rows.jobCount(endedJobs)).isZero();
        assertThat(rows.deletionsOf("photos/" + endedQueued + ".jpg")).isEqualTo(1);
        assertThat(rows.deletionsOf("photos/" + endedRegistered + ".jpg")).isEqualTo(1);
        expectError(SessionRequests.get(user, endedSession), 404, "NOT_FOUND");

        // 다른 책(열린 세션)의 사진은 건드리지 않는다
        assertThat(photos.status(openQueued)).isEqualTo("queued");
        assertThat(photos.status(openRegistered)).isEqualTo("registered");
        assertThat(rows.jobCount(openJobs)).isEqualTo(1);
        assertThat(rows.deletionsOf("photos/" + openQueued + ".jpg")).isZero();
    }

    /** 등록하고 저장소에 올린 뒤 완료 통보까지 해 queued(작업 행 있음)로 만든 사진의 ID */
    private static String queuedPhoto(TestUser user, String sessionId, int shotOrder) {
        JsonNode registered =
                expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(shotOrder, BYTE_SIZE)), 201);
        String photoId = registered.get("photoId").asString();
        assertThat(PhotoRequests.upload(registered, new byte[(int) BYTE_SIZE]))
                .as("저장소 PUT")
                .isEqualTo(200);
        expectJson(PhotoRequests.uploaded(user, photoId), 202);
        return photoId;
    }

    /** 등록만 한(registered) 사진의 ID */
    private static String registeredPhoto(TestUser user, String sessionId, int shotOrder) {
        return expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(shotOrder, BYTE_SIZE)), 201)
                .get("photoId")
                .asString();
    }
}
