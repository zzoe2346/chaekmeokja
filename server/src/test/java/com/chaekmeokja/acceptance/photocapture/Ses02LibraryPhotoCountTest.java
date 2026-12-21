package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-02 서재의 열린 세션이 사진 수를 보인다. {@code GET /library}의 {@code openSession.photoCount}.
 * <p>
 * V27의 "다시 찍기는 세지 않음"은 다시 찍기({@code replacesPhotoId})가 단위 6(REV-08)에서 생기므로 여기서는 빼고,
 * 등록한 수만 확인한다.
 */
class Ses02LibraryPhotoCountTest extends AcceptanceTest {

    @Test
    @DisplayName("SES-02 V27 GET /library의 openSession.photoCount가 등록한 수 → 0장 0, 1장 1, 3장 3")
    void libraryOpenSessionShowsRegisteredCount() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);

        JsonNode before = LibraryRequests.library(user).get("openSession");
        assertThat(before.get("id").asString()).isEqualTo(sessionId);
        assertThat(before.get("photoCount").asInt()).isZero();

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(1, 812345)), 201);
        assertThat(LibraryRequests.library(user)
                        .get("openSession")
                        .get("photoCount")
                        .asInt())
                .isEqualTo(1);

        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(2, 812345)), 201);
        expectJson(PhotoRequests.register(user, sessionId, PhotoRequests.body(3, 812345)), 201);

        JsonNode after = LibraryRequests.library(user).get("openSession");
        assertThat(after.get("id").asString()).isEqualTo(sessionId);
        assertThat(after.get("photoCount").asInt()).isEqualTo(3);
    }
}
