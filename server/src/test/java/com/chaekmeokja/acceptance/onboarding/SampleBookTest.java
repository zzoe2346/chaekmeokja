package com.chaekmeokja.acceptance.onboarding;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import java.io.IOException;
import java.io.InputStream;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.stream.Collectors;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 온보딩 예시 책({@code POST /onboarding/sample-book}). 윤동주 「하늘과 바람과 별과 시」의 「서시」 한 쪽으로 워커 없이 되짚어 보기를 해 본다.
 * 문장 다섯 줄 중 첫 줄은 밑줄 표시, 둘째 줄은 AI 추천이다(붙어 있어 묶기를 해 볼 수 있다).
 */
class SampleBookTest extends AcceptanceTest {

    private static final String FIRST = "죽는 날까지 하늘을 우러러 한 점 부끄럼이 없기를";

    private static final String SECOND = "잎새에 이는 바람에도 나는 괴로워했다";

    @Test
    @DisplayName("손님이 예시 책을 두 번 부름 → 둘 다 200 같은 bookId·sessionId·photoId / 다른 사용자는 다른 ID")
    void sameUserGetsSameSample() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        TestUser other = OnboardingRequests.guestUser(api(), this::api);

        JsonNode first = expectJson(OnboardingRequests.sampleBook(guest), 200);
        JsonNode second = expectJson(OnboardingRequests.sampleBook(guest), 200);
        JsonNode others = expectJson(OnboardingRequests.sampleBook(other), 200);

        assertThat(first.get("bookId").asString()).startsWith("bk_");
        assertThat(first.get("sessionId").asString()).startsWith("se_");
        assertThat(first.get("photoId").asString()).startsWith("ph_");
        assertThat(second).isEqualTo(first);
        assertThat(others.get("bookId").asString())
                .isNotEqualTo(first.get("bookId").asString());
        assertThat(others.get("sessionId").asString())
                .isNotEqualTo(first.get("sessionId").asString());
        assertThat(others.get("photoId").asString())
                .isNotEqualTo(first.get("photoId").asString());
    }

    @Test
    @DisplayName("예시 책 → 제목 하늘과 바람과 별과 시·저자 윤동주·읽는 중, 책 상세의 독서 수 0(스캔 세션)")
    void sampleBookShape() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        String bookId = expectJson(OnboardingRequests.sampleBook(guest), 200)
                .get("bookId")
                .asString();

        JsonNode book =
                expectJson(guest.api().get().uri("/books/{bookId}", bookId).exchange(), 200);

        assertThat(book.get("title").asString()).isEqualTo("하늘과 바람과 별과 시");
        assertThat(book.get("author").asString()).isEqualTo("윤동주");
        assertThat(book.get("status").asString()).isEqualTo("reading");
        assertThat(book.get("sessionTotal").asLong()).isZero();
    }

    @Test
    @DisplayName("예시 세션의 되짚어 보기 → reviewing, 사진 1장 ready·문장 5, 표시 1(0~0 underline 첫 문장)·추천 1(1~1 둘째 문장)")
    void sampleReviewHasMarkAndRecommendation() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        JsonNode sample = expectJson(OnboardingRequests.sampleBook(guest), 200);

        JsonNode review = expectJson(
                OnboardingRequests.review(guest, sample.get("sessionId").asString()), 200);

        assertThat(review.get("status").asString()).isEqualTo("reviewing");
        assertThat(review.get("photos")).hasSize(1);
        JsonNode photo = review.get("photos").get(0);
        assertThat(photo.get("photoId").asString())
                .isEqualTo(sample.get("photoId").asString());
        assertThat(photo.get("status").asString()).isEqualTo("ready");
        assertThat(photo.get("sentenceCount").asInt()).isEqualTo(5);
        assertThat(photo.get("marked")).hasSize(1);
        assertThat(photo.get("marked").get(0).get("start").asInt()).isZero();
        assertThat(photo.get("marked").get(0).get("end").asInt()).isZero();
        assertThat(photo.get("marked").get(0).get("markType").asString()).isEqualTo("underline");
        assertThat(photo.get("marked").get(0).get("text").asString()).isEqualTo(FIRST);
        assertThat(photo.get("recommended")).hasSize(1);
        assertThat(photo.get("recommended").get(0).get("start").asInt()).isEqualTo(1);
        assertThat(photo.get("recommended").get(0).get("text").asString()).isEqualTo(SECOND);
        assertThat(photo.get("recommendation").asString()).isEqualTo("done");
    }

    @Test
    @DisplayName("예시 세션에서 두 문장을 골라 마침 → 임시 저장 200, 완료 200 highlightIds 2개, 요약 200 photoCount 1·savedCount 2")
    void sampleReviewCanBeCompleted() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        JsonNode sample = expectJson(OnboardingRequests.sampleBook(guest), 200);
        String sessionId = sample.get("sessionId").asString();
        String photoId = sample.get("photoId").asString();

        Map<String, Object> draft = new LinkedHashMap<>();
        draft.put("selections", List.of(Map.of("start", 0, "end", 0), Map.of("start", 2, "end", 2)));
        draft.put("manualTexts", List.of());
        draft.put("skipped", false);
        expectJson(
                guest.api()
                        .put()
                        .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(draft)
                        .exchange(),
                200);

        JsonNode completed = expectJson(OnboardingRequests.complete(guest, sessionId), 200);
        assertThat(completed.get("highlightIds")).hasSize(2);

        JsonNode summary = expectJson(OnboardingRequests.summary(guest, sessionId), 200);
        assertThat(summary.get("photoCount").asInt()).isEqualTo(1);
        assertThat(summary.get("savedCount").asInt()).isEqualTo(2);
    }

    @Test
    @DisplayName("남의 예시 세션 되짚어 보기 → 404 NOT_FOUND / 주인은 200")
    void otherUsersSampleSessionIsHidden() {
        TestUser owner = OnboardingRequests.guestUser(api(), this::api);
        TestUser stranger = OnboardingRequests.guestUser(api(), this::api);
        String sessionId = expectJson(OnboardingRequests.sampleBook(owner), 200)
                .get("sessionId")
                .asString();

        expectError(OnboardingRequests.review(stranger, sessionId), 404, "NOT_FOUND");
        expectJson(OnboardingRequests.review(owner, sessionId), 200);
    }

    @Test
    @DisplayName("예시 사진의 이미지 → 200 주소, 받으면 서시 그림 파일 그대로 / 남의 사진이면 404")
    void sampleImageIsServed() throws IOException, InterruptedException {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        TestUser stranger = OnboardingRequests.guestUser(api(), this::api);
        String photoId = expectJson(OnboardingRequests.sampleBook(guest), 200)
                .get("photoId")
                .asString();

        JsonNode image = expectJson(
                guest.api().get().uri("/photos/{photoId}/image", photoId).exchange(), 200);
        HttpResponse<byte[]> file = HttpClient.newHttpClient()
                .send(
                        HttpRequest.newBuilder(URI.create(image.get("url").asString()))
                                .GET()
                                .build(),
                        HttpResponse.BodyHandlers.ofByteArray());

        assertThat(file.statusCode()).isEqualTo(200);
        assertThat(file.body()).isEqualTo(sampleJpeg());
        expectError(stranger.api().get().uri("/photos/{photoId}/image", photoId).exchange(), 404, "NOT_FOUND");
    }

    @Test
    @DisplayName("예시 책을 지운 뒤 다시 부름 → 200 새 bookId·sessionId, 새 세션도 되짚어 보기 문장 5")
    void deletedSampleIsCreatedAgain() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        JsonNode first = expectJson(OnboardingRequests.sampleBook(guest), 200);
        guest.api()
                .delete()
                .uri("/books/{bookId}", first.get("bookId").asString())
                .exchange()
                .expectStatus()
                .isNoContent();

        JsonNode again = expectJson(OnboardingRequests.sampleBook(guest), 200);

        assertThat(again.get("bookId").asString())
                .isNotEqualTo(first.get("bookId").asString());
        assertThat(again.get("sessionId").asString())
                .isNotEqualTo(first.get("sessionId").asString());
        JsonNode review = expectJson(
                OnboardingRequests.review(guest, again.get("sessionId").asString()), 200);
        assertThat(review.get("photos").get(0).get("sentenceCount").asInt()).isEqualTo(5);
    }

    @Test
    @DisplayName("같은 제목·저자의 책이 이미 있음 → 예시 책은 그 책을 씀(bookId 같음)")
    void existingSameBookIsReused() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);
        String bookId = expectJson(
                        guest.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", "하늘과 바람과 별과 시", "author", "윤동주"))
                                .exchange(),
                        201)
                .get("id")
                .asString();

        JsonNode sample = expectJson(OnboardingRequests.sampleBook(guest), 200);

        assertThat(sample.get("bookId").asString()).isEqualTo(bookId);
    }

    @Test
    @DisplayName("같은 사용자가 예시 책을 동시에 네 번 부름 → 모두 200, ID 하나 / 서재의 예시 책 하나")
    void concurrentCallsMakeOneSample() {
        TestUser guest = OnboardingRequests.guestUser(api(), this::api);

        List<JsonNode> bodies = Concurrently.run(4, i -> expectJson(OnboardingRequests.sampleBook(guest), 200));

        Set<String> sessions =
                bodies.stream().map(b -> b.get("sessionId").asString()).collect(Collectors.toSet());
        Set<String> books = bodies.stream().map(b -> b.get("bookId").asString()).collect(Collectors.toSet());
        assertThat(sessions).hasSize(1);
        assertThat(books).hasSize(1);
        JsonNode list = expectJson(guest.api().get().uri("/books").exchange(), 200);
        assertThat(list.get("items")).hasSize(1);
    }

    @Test
    @DisplayName("로그인 없이 예시 책 → 401 UNAUTHORIZED")
    void loginRequired() {
        expectLoginRequired(api(), c -> c.post().uri("/onboarding/sample-book").exchange());
    }

    private static byte[] sampleJpeg() throws IOException {
        try (InputStream in = SampleBookTest.class.getClassLoader().getResourceAsStream("sample/seosi.jpg")) {
            assertThat(in).as("예시 그림 파일").isNotNull();
            return in.readAllBytes();
        }
    }
}
