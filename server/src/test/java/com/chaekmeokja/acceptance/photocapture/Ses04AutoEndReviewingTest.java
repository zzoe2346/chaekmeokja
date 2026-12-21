package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.time.Duration;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * SES-04 사진이 있는 세션은 자동 종료 뒤 되짚어 보기({@code reviewing})로 간다
 * ( 자동 종료 UPDATE).
 * 세션은 {@code TestClock.START}(2026-11-02T00:00:00Z)에 시작하므로 자동 종료 시각은 2026-11-02T06:00:00Z다.
 * 시계를 1시간 넘게 움직이면 액세스 토큰이 만료되므로 그 뒤 요청은 {@code refreshed(user)}로 부른다.
 */
class Ses04AutoEndReviewingTest extends AcceptanceTest {

    @Test
    @DisplayName("SES-04 V26 사진 1장 있는 세션이 6시간 지남 → GET /sessions/{id}가 reviewing, endedReason auto / 0장 → done")
    void autoEndWithPhotoGoesToReviewing() {
        TestUser withPhoto = signUp();
        String photoSession = SessionRequests.startWithNewBook(withPhoto);
        expectJson(PhotoRequests.register(withPhoto, photoSession, PhotoRequests.body(1, 812345)), 201);
        TestUser withoutPhoto = signUp();
        String emptySession = SessionRequests.startWithNewBook(withoutPhoto);

        clock().advance(Duration.ofHours(6).plusSeconds(1));
        withPhoto = refreshed(withPhoto);
        withoutPhoto = refreshed(withoutPhoto);

        JsonNode reviewing = expectJson(SessionRequests.get(withPhoto, photoSession), 200);
        assertThat(reviewing.get("status").asString()).isEqualTo("reviewing");
        assertThat(reviewing.get("endedReason").asString()).isEqualTo("auto");
        assertThat(reviewing.get("endedAt").asString()).isEqualTo("2026-11-02T06:00:00Z");
        assertThat(reviewing.get("photoCount").asInt()).isEqualTo(1);

        JsonNode done = expectJson(SessionRequests.get(withoutPhoto, emptySession), 200);
        assertThat(done.get("status").asString()).isEqualTo("done");
        assertThat(done.get("endedReason").asString()).isEqualTo("auto");
        assertThat(done.get("endedAt").asString()).isEqualTo("2026-11-02T06:00:00Z");
    }
}
