package com.chaekmeokja.review;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.lang.reflect.RecordComponent;
import java.util.ArrayList;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CopyOnWriteArrayList;
import javax.sql.DataSource;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.ApplicationEvent;
import org.springframework.context.ApplicationListener;
import org.springframework.context.PayloadApplicationEvent;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 되짚어 보기 완료가 내는 {@code ReviewCompleted}(ADR 0013, 처리 트랜잭션 5번: "ID는 내부 ID이고 문장 글은 넣지 않는다").
 * <p>
 * 받는 쪽은 아직 없어 그 자리를 테스트용 리스너로 채운다. 요청은 실제 포트의 서버 스레드에서 돌아
 * {@code @RecordApplicationEvents}(테스트 스레드에 묶임)로는 잡히지 않으므로, 모든 이벤트를 받는 리스너가 이 이름의 이벤트만 모은다.
 * 이벤트 타입은 이 단위에서 생기므로 클래스를 import하지 않고 이름과 record 칸으로 본다(구현 전에도 컴파일된다).
 * 다른 모듈은 목으로 바꾸지 않는다. DB를 보므로 인수 테스트 밖에 둔다.
 */
@Import(ReviewCompletedEventTest.Listener.class)
class ReviewCompletedEventTest extends AcceptanceTest {

    private static final String EVENT_TYPE = "com.chaekmeokja.review.ReviewCompleted";

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private Recorder recorder;

    @BeforeEach
    void clearRecorder() {
        recorder.received.clear();
    }

    @Test
    @DisplayName(
            "ADR 0013 V40 완료 → ReviewCompleted 1개, highlightIds가 confirmed 행 ID와 같고, 문장 글을 담은 칸이 없다 / 409로 끝나면 → 0개")
    void completionPublishesIdsOnly() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);

        // 409로 끝나면 0개: 사진 하나가 아직 분석 중
        String notReady = startSession(user, "분석이 덜 끝난 책");
        String readyPhoto = registerPhoto(user, notReady, 1);
        String processingPhoto = registerPhoto(user, notReady, 2);
        endSession(user, notReady);
        worker.standardPhoto(readyPhoto);
        worker.status(processingPhoto, "processing");

        expectError(complete(user, notReady), 409, "REVIEW_NOT_READY");
        assertThat(recorder.received).isEmpty();

        // 완료 → 1개: 표준 사진에 직접 입력까지 더해 문장 글이 이벤트에 새는지 본다
        String sessionId = startSession(user, "마쳐서 이벤트를 낼 책");
        String photoId = registerPhoto(user, sessionId, 1);
        endSession(user, sessionId);
        worker.standardPhoto(photoId);
        String manual = "이벤트에 실리면 안 되는 내 문장";
        Map<String, Object> draft = new LinkedHashMap<>();
        draft.put("selections", List.of(Map.of("start", 1, "end", 2), Map.of("start", 4, "end", 4)));
        draft.put("manualTexts", List.of(manual));
        draft.put("skipped", false);
        expectJson(
                user.api()
                        .put()
                        .uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(draft)
                        .exchange(),
                200);

        expectJson(complete(user, sessionId), 200);

        assertThat(recorder.received).hasSize(1);
        Object event = recorder.received.get(0);
        Map<String, Object> fields = fields(event);
        long internalSessionId =
                jdbc.queryForObject("SELECT id FROM reading_sessions WHERE public_id = ?", Long.class, sessionId);
        long internalUserId = jdbc.queryForObject("SELECT id FROM users WHERE public_id = ?", Long.class, user.id());
        List<Long> confirmedIds = jdbc.queryForList(
                "SELECT id FROM highlights WHERE session_id = ? AND review_status = 'confirmed'",
                Long.class,
                internalSessionId);
        assertThat(confirmedIds).hasSize(3);
        assertThat(jdbc.queryForObject(
                        "SELECT count(*) FROM highlights WHERE session_id = ? AND review_status = 'dismissed'",
                        Long.class,
                        internalSessionId))
                .isPositive();

        assertThat(fields).containsKeys("userId", "sessionId", "highlightIds");
        assertThat(asLong(fields.get("userId"))).isEqualTo(internalUserId);
        assertThat(asLong(fields.get("sessionId"))).isEqualTo(internalSessionId);
        assertThat(asLongs(fields.get("highlightIds"))).containsExactlyInAnyOrderElementsOf(confirmedIds);

        // 문장 글을 담은 칸이 없다: 글자 값인 칸이 없고, 어느 칸의 값에도 문장 글이 없다
        for (Map.Entry<String, Object> field : fields.entrySet()) {
            assertThat(holdsText(field.getValue()))
                    .as("글자 값 칸: " + field.getKey())
                    .isFalse();
        }
        String printed = event.toString();
        for (int idx = 0; idx < 10; idx++) {
            assertThat(printed).doesNotContain(WorkerResults.text(idx));
        }
        assertThat(printed).doesNotContain(manual);
    }

    /** 이벤트가 record면 칸 이름과 값. record가 아니면 실패한다({@code ReviewCompleted(userId, sessionId, highlightIds)}) */
    private static Map<String, Object> fields(Object event) {
        RecordComponent[] components = event.getClass().getRecordComponents();
        assertThat(components).as("ReviewCompleted는 record").isNotNull();
        Map<String, Object> fields = new LinkedHashMap<>();
        for (RecordComponent c : components) {
            try {
                c.getAccessor().setAccessible(true);
                fields.put(c.getName(), c.getAccessor().invoke(event));
            } catch (ReflectiveOperationException e) {
                throw new IllegalStateException("칸을 읽지 못했다: " + c.getName(), e);
            }
        }
        return fields;
    }

    private static long asLong(Object value) {
        assertThat(value).as("내부 ID는 숫자").isInstanceOf(Number.class);
        return ((Number) value).longValue();
    }

    private static List<Long> asLongs(Object value) {
        assertThat(value).as("highlightIds는 모음").isInstanceOf(Collection.class);
        List<Long> ids = new ArrayList<>();
        for (Object id : (Collection<?>) value) {
            ids.add(asLong(id));
        }
        return ids;
    }

    /** 글자 값이거나 글자 값을 담은 모음인지 */
    private static boolean holdsText(Object value) {
        if (value instanceof CharSequence) {
            return true;
        }
        if (value instanceof Collection<?> values) {
            return values.stream().anyMatch(ReviewCompletedEventTest::holdsText);
        }
        if (value instanceof Map<?, ?> map) {
            return map.values().stream().anyMatch(ReviewCompletedEventTest::holdsText);
        }
        return false;
    }

    private static String startSession(TestUser user, String bookTitle) {
        String bookId = expectJson(
                        user.api()
                                .post()
                                .uri("/books")
                                .contentType(MediaType.APPLICATION_JSON)
                                .body(Map.of("title", bookTitle))
                                .exchange(),
                        201)
                .get("id")
                .asString();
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

    private static String registerPhoto(TestUser user, String sessionId, int shotOrder) {
        Map<String, Object> body = new LinkedHashMap<>();
        body.put("shotOrder", shotOrder);
        body.put("pageNumber", 158);
        body.put("contentType", "image/jpeg");
        body.put("byteSize", 812345);
        body.put("blurScore", 0.82);
        body.put("replacesPhotoId", null);
        body.put("clientOcr", null);
        JsonNode registered = expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/photos", sessionId)
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(body)
                        .exchange(),
                201);
        return registered.get("photoId").asString();
    }

    private static void endSession(TestUser user, String sessionId) {
        expectJson(
                user.api()
                        .post()
                        .uri("/sessions/{sessionId}/end", sessionId)
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of())
                        .exchange(),
                200);
    }

    private static RestTestClient.ResponseSpec complete(TestUser user, String sessionId) {
        return user.api()
                .post()
                .uri("/sessions/{sessionId}/review/complete", sessionId)
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .exchange();
    }

    /** 받는 쪽 자리. 서버가 낸 이벤트 가운데 이름이 {@link #EVENT_TYPE}인 것만 모은다 */
    static class Recorder implements ApplicationListener<ApplicationEvent> {

        final CopyOnWriteArrayList<Object> received = new CopyOnWriteArrayList<>();

        @Override
        public void onApplicationEvent(ApplicationEvent event) {
            Object payload = event instanceof PayloadApplicationEvent<?> p ? p.getPayload() : event;
            if (payload.getClass().getName().equals(EVENT_TYPE)) {
                received.add(payload);
            }
        }
    }

    @TestConfiguration(proxyBeanMethods = false)
    static class Listener {

        @Bean
        Recorder reviewCompletedRecorder() {
            return new Recorder();
        }
    }
}
