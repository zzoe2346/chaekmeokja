package com.chaekmeokja.acceptance.accountpurge;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AccountPurges;
import com.chaekmeokja.acceptance.support.TestClock;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicInteger;
import org.awaitility.Awaitility;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 계정 완전 삭제 테스트의 준비. 계정의 데이터는 앱처럼 API로 만들고(책, 세션, 사진, 되짚어 보기, 기기, 동의, 오늘의 복습),
 * API로 만들 수 없는 것만 {@link PurgeRows}로 넣는다. 다른 패키지의 같은 도우미는 package-private이라 필요한 만큼 따로 둔다.
 * <p>
 * DB는 모든 테스트가 같이 쓰므로 다른 테스트가 지운 계정이 남아 있다. {@code purge()}는 한 번에 {@code batch-size}개를 지운 순으로
 * 고르므로, 남은 계정이 이 테스트의 계정보다 먼저 뽑힌다. 그래서 테스트마다 다른 테스트가 쓰지 않는 먼 시각({@link #nextBase()})에서
 * 시작해, 그 전에 지운 계정을 모두 비운 뒤({@link #drain}) 시나리오를 시작한다.
 */
final class PurgeSetup {

    static final long BYTE_SIZE = 812345;

    private static final Set<String> RESTRICTED_HEADERS =
            Set.of("content-length", "host", "connection", "expect", "upgrade");

    private static final HttpClient HTTP = HttpClient.newHttpClient();

    private static final AtomicInteger BASES = new AtomicInteger();

    /** 되짚어 보기 완료 뒤 커밋 뒤에 생기는 임베딩 작업을 기다리는 시간 */
    private static final Duration WAIT = Duration.ofSeconds(10);

    private PurgeSetup() {}

    /**
     * 이 테스트가 시작할 시각: {@code TestClock.START}에서 10년 뒤부터 테스트마다 30일씩 뒤. 다른 테스트는 이만큼 시계를 움직이지 않고,
     * 앞 계정 삭제 테스트의 계정(길어야 8일 움직인다)은 다음 테스트의 {@link #drain}에서 모두 지울 수 있는 때가 된다.
     */
    static Instant nextBase() {
        return TestClock.START.plus(Duration.ofDays(3650L + 30L * BASES.getAndIncrement()));
    }

    /** 지금 지울 수 있는(지운 지 1일이 지난) 계정이 없어지거나 더 줄지 않을 때까지 {@code purge()}를 부른다. 시나리오 전에만 쓴다 */
    static void drain(AccountPurges purges, PurgeRows rows, Instant now) {
        long left = rows.purgeableAccounts(now);
        for (int i = 0; i < 500 && left > 0; i++) {
            purges.purge();
            long after = rows.purgeableAccounts(now);
            if (after >= left) {
                return;
            }
            left = after;
        }
    }

    /** {@code DELETE /me}({@code confirm: DELETE}) → 202 */
    static void deleteAccount(TestUser user) {
        user.api()
                .method(HttpMethod.DELETE)
                .uri("/me")
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("confirm", "DELETE"))
                .exchange()
                .expectStatus()
                .isAccepted();
    }

    /** 책 하나, 끝난 세션({@code reviewing}) 하나, 그 세션에 등록한 사진 한 장 */
    record Ended(String bookId, String sessionId, String photoId) {}

    /** 이 제목의 책으로 세션을 시작해 사진 한 장을 등록하고 끝낸다 */
    static Ended endedAccount(TestUser user, String title) {
        String bookId = addBook(user, title);
        String sessionId = startSession(user, bookId);
        String photoId = registerPhoto(user, sessionId, 1);
        endSession(user, sessionId);
        return new Ended(bookId, sessionId, photoId);
    }

    /** 이 제목의 책으로 세션을 시작해 사진 한 장을 등록하고 끝내지 않는다(열린 세션) */
    static Ended openAccount(TestUser user, String title) {
        String bookId = addBook(user, title);
        String sessionId = startSession(user, bookId);
        String photoId = registerPhoto(user, sessionId, 1);
        return new Ended(bookId, sessionId, photoId);
    }

    /** {@link #fullAccount}가 만든 것 */
    record Full(String bookId, String sessionId, List<String> photoIds, List<String> highlightIds) {}

    /**
     * 모든 표에 행이 있는 계정: 책, 끝난 세션, 저장소에 올린 사진 2장과 분석 작업, 페이지 문장(표준 사진), 임시 저장, 문장(완료), 문장의 임베딩 작업,
     * 오늘의 복습, AI 교정 횟수, 멱등성 장부(완료의 {@code Idempotency-Key}), 기기, 동의 기록, 리프레시 토큰(로그인).
     */
    static Full fullAccount(TestUser user, WorkerResults worker, PurgeRows rows, String title, Instant now) {
        long userId = rows.internalId(user.id());
        String deviceId = UUID.randomUUID().toString();
        user.api()
                .put()
                .uri("/me/devices/{deviceId}", deviceId)
                .contentType(MediaType.APPLICATION_JSON)
                .body(Map.of("platform", "ios", "pushToken", "push-" + deviceId, "appVersion", "1.0.0"))
                .exchange()
                .expectStatus()
                .isNoContent();
        expectJson(
                user.api()
                        .post()
                        .uri("/me/agreements")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of(
                                "ageConfirmed",
                                true,
                                "termsVersion",
                                "2026-10-01",
                                "privacyVersion",
                                "2026-10-01",
                                "aiProcessingVersion",
                                "2026-11-13"))
                        .exchange(),
                200);

        String bookId = addBook(user, title);
        String sessionId = startSession(user, bookId);
        List<String> photoIds = List.of(uploadedPhoto(user, sessionId, 1), uploadedPhoto(user, sessionId, 2));
        endSession(user, sessionId);
        for (String photoId : photoIds) {
            worker.standardPhoto(photoId);
            Map<String, Object> draft = new LinkedHashMap<>();
            draft.put("selections", List.of(Map.of("start", 1, "end", 2)));
            draft.put("manualTexts", List.of());
            draft.put("skipped", false);
            expectJson(
                    user.api()
                            .put()
                            .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                            .contentType(MediaType.APPLICATION_JSON)
                            .body(draft)
                            .exchange(),
                    200);
        }
        JsonNode completed = expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/review/complete", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .exchange(),
                200);
        List<String> highlightIds = new ArrayList<>();
        completed.get("highlightIds").forEach(id -> highlightIds.add(id.asString()));

        // 오늘의 복습: GET /library가 오늘 행이 없으면 만든다
        expectJson(user.api().get().uri("/library").exchange(), 200);

        rows.insertAiUsage(userId, now);

        Awaitility.await()
                .atMost(WAIT)
                .pollInterval(Duration.ofMillis(200))
                .untilAsserted(() -> assertThat(rows.queuedEmbedJobs(userId))
                        .as("준비: 임베딩 작업")
                        .isPositive());
        return new Full(bookId, sessionId, photoIds, highlightIds);
    }

    static String addBook(TestUser user, String title) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", title))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    static String startSession(TestUser user, String bookId) {
        return expectJson(
                        user.api()
                                .post()
                                .uri("/sessions")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("bookId", bookId))
                                .exchange(),
                        201)
                .get("id")
                .asString();
    }

    static void endSession(TestUser user, String sessionId) {
        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);
    }

    /** 사진을 등록만 한다(저장소에 올리지 않음). 사진 ID(ph_…) */
    static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
        return expectJson(register(user, sessionId, shotOrder), 201)
                .get("photoId")
                .asString();
    }

    /** 사진을 등록하고 저장소에 올린 뒤 완료 통보까지 한다(분석 작업이 생긴다). 사진 ID(ph_…) */
    static String uploadedPhoto(TestUser user, String sessionId, int shotOrder) {
        JsonNode registered = expectJson(register(user, sessionId, shotOrder), 201);
        String photoId = registered.get("photoId").asString();
        assertThat(upload(registered, new byte[(int) BYTE_SIZE]))
                .as("준비: 저장소 PUT")
                .isEqualTo(200);
        expectJson(user.api().post().uri("/photos/{photoId}/uploaded", photoId).exchange(), 202);
        return photoId;
    }

    private static RestTestClient.ResponseSpec register(TestUser user, String sessionId, int shotOrder) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", BYTE_SIZE);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/photos", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 등록 응답의 {@code uploadUrl}로 {@code uploadHeaders}를 붙여 저장소에 직접 PUT한다. 저장소의 HTTP 상태 */
    private static int upload(JsonNode registered, byte[] content) {
        HttpRequest.Builder request = HttpRequest.newBuilder(
                        URI.create(registered.get("uploadUrl").asString()))
                .PUT(HttpRequest.BodyPublishers.ofByteArray(content));
        for (Map.Entry<String, JsonNode> header :
                registered.get("uploadHeaders").properties()) {
            if (!RESTRICTED_HEADERS.contains(header.getKey().toLowerCase())) {
                request.header(header.getKey(), header.getValue().asString());
            }
        }
        try {
            return HTTP.send(request.build(), HttpResponse.BodyHandlers.discarding())
                    .statusCode();
        } catch (IOException e) {
            throw new IllegalStateException("저장소에 올리지 못했다", e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        }
    }
}
