package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-13 서재의 {@code pending}에 마치지 않은 되짚어 보기({@code reviewing} 세션)가 최근 순으로 나온다. 사용자당 열린 세션은 하나라 세션은
 * 차례로 시작하고 끝낸다. 시계는 테스트마다 {@code 2026-11-02T00:00:00Z}에서 시작한다.
 */
class Rev13LibraryPendingTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-13 V44 reviewing 세션 2개(사진 3장 중 draft 1장, 사진 1장) + 마친 세션 1개 → pending 2줄, ended_at 최근 순, type review, bookTitle, photoCount, remainingPhotoCount 2와 1, pendingTotal 2")
    void pendingRows() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);

        // 00:10에 끝난 reviewing 세션: 사진 3장 중 1장에 임시 저장
        String threePhotos = MoreSessions.startSession(user, "세 장 찍은 책");
        String draftedPhoto = ReviewSetup.registerPhoto(user, threePhotos, 1);
        ReviewSetup.registerPhoto(user, threePhotos, 2);
        ReviewSetup.registerPhoto(user, threePhotos, 3);
        clock().advance(Duration.ofMinutes(10));
        ReviewSetup.endSession(user, threePhotos);
        worker.standardPhoto(draftedPhoto);
        expectJson(DraftRequests.put(user, threePhotos, draftedPhoto, DraftRequests.selections(range(1, 2))), 200);

        // 00:20에 끝난 reviewing 세션: 사진 1장
        String onePhoto = MoreSessions.startSession(user, "한 장 찍은 책");
        ReviewSetup.registerPhoto(user, onePhoto, 1);
        clock().advance(Duration.ofMinutes(10));
        ReviewSetup.endSession(user, onePhoto);

        // 00:30에 끝나고 되짚어 보기를 마친 세션(가장 최근이지만 pending이 아니다)
        String completed = MoreSessions.startSession(user, "마친 책");
        String completedPhoto = ReviewSetup.registerPhoto(user, completed, 1);
        clock().advance(Duration.ofMinutes(10));
        ReviewSetup.endSession(user, completed);
        worker.standardPhoto(completedPhoto);
        CompleteRequests.completed(user, completed);

        JsonNode library = LibraryRequests.library(user);

        assertThat(LibraryRequests.pendingSessionIds(library)).containsExactly(onePhoto, threePhotos);
        assertThat(library.get("pendingTotal").asInt()).isEqualTo(2);

        JsonNode first = library.get("pending").get(0);
        assertThat(first.properties().stream().map(e -> e.getKey()).toList())
                .containsExactlyInAnyOrder(
                        "type", "sessionId", "bookTitle", "photoCount", "remainingPhotoCount", "endedAt");
        assertThat(first.get("type").asString()).isEqualTo("review");
        assertThat(first.get("sessionId").asString()).isEqualTo(onePhoto);
        assertThat(first.get("bookTitle").asString()).isEqualTo("한 장 찍은 책");
        assertThat(first.get("photoCount").asInt()).isEqualTo(1);
        assertThat(first.get("remainingPhotoCount").asInt()).isEqualTo(1);
        assertThat(first.get("endedAt").asString()).isEqualTo("2026-11-02T00:20:00Z");

        JsonNode second = library.get("pending").get(1);
        assertThat(second.get("type").asString()).isEqualTo("review");
        assertThat(second.get("sessionId").asString()).isEqualTo(threePhotos);
        assertThat(second.get("bookTitle").asString()).isEqualTo("세 장 찍은 책");
        assertThat(second.get("photoCount").asInt()).isEqualTo(3);
        assertThat(second.get("remainingPhotoCount").asInt()).isEqualTo(2);
        assertThat(second.get("endedAt").asString()).isEqualTo("2026-11-02T00:10:00Z");
    }

    @Test
    @DisplayName("REV-13 V45 다른 사용자의 reviewing 세션 → 내 pending·pendingTotal에 없음 / 내 세션은 나옴")
    void otherUsersSessionsHidden() {
        TestUser other = signUp();
        String othersSession = MoreSessions.startSession(other, "남이 찍은 책");
        ReviewSetup.registerPhoto(other, othersSession, 1);
        ReviewSetup.endSession(other, othersSession);
        TestUser me = signUp();
        String mySession = MoreSessions.startSession(me, "내가 찍은 책");
        ReviewSetup.registerPhoto(me, mySession, 1);
        ReviewSetup.endSession(me, mySession);

        JsonNode mine = LibraryRequests.library(me);
        assertThat(LibraryRequests.pendingSessionIds(mine)).containsExactly(mySession);
        assertThat(mine.get("pendingTotal").asInt()).isEqualTo(1);

        // 대조: 남의 서재에는 남의 세션만 나온다
        JsonNode others = LibraryRequests.library(other);
        assertThat(LibraryRequests.pendingSessionIds(others)).containsExactly(othersSession);
        assertThat(others.get("pendingTotal").asInt()).isEqualTo(1);
    }

    @Test
    @DisplayName("REV-13 V46 reviewing 세션 21개 → pending 20줄, pendingTotal 21")
    void pendingCapped() {
        TestUser user = signUp();
        List<String> sessionIds = new ArrayList<>();
        for (int i = 0; i < 21; i++) {
            String sessionId = MoreSessions.startSession(user, "이어 볼 책 " + i);
            ReviewSetup.registerPhoto(user, sessionId, 1);
            clock().advance(Duration.ofMinutes(1));
            ReviewSetup.endSession(user, sessionId);
            sessionIds.add(sessionId);
        }

        JsonNode library = LibraryRequests.library(user);

        assertThat(library.get("pending")).hasSize(20);
        assertThat(library.get("pendingTotal").asInt()).isEqualTo(21);
        // 가장 먼저 끝낸 세션(0번)이 빠지고 최근 순
        assertThat(LibraryRequests.pendingSessionIds(library))
                .containsExactlyElementsOf(sessionIds.subList(1, 21).reversed());
    }
}
