package com.chaekmeokja.acceptance.commonopenapiexport;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 실제 책 상세({@code GET /books/{bookId}})와 되짚어 보기({@code GET /sessions/{sessionId}/review}) 응답이 저장소 OpenAPI 문서의
 * 스키마에 맞는다. 스키마 이름은 문서의 경로 200 응답에서 읽는다.
 * 워커가 쓰는 페이지 문장만 {@link WorkerResults}로 쓴다.
 */
class BookAndReviewSchemaTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("API-03 V10 세션 2개, 문장 3개인 책의 실제 GET /books/{bookId} 응답 → 스키마 검증 통과 / 대조: sessions를 지운 본문 → 검증 실패")
    void bookDetailMatchesSchema() {
        WorkerResults worker = new WorkerResults(dataSource);
        TestUser user = signUp();
        String bookId = SchemaSetup.addBook(user, "상세 스키마를 볼 책");
        SchemaSetup.complete(user, worker, bookId, List.of("첫 세션의 첫 문장", "첫 세션의 둘째 문장"));
        SchemaSetup.complete(user, worker, bookId, List.of("둘째 세션의 문장"));

        JsonNode body = SchemaSetup.book(user, bookId);
        assertThat(body.get("sessions")).hasSize(2);
        assertThat(body.get("highlightCount").asInt()).isEqualTo(3);

        ObjectNode document = OpenApiSchemas.document();
        String schemaName = DocumentSchemas.okResponse(document, "/books/{bookId}", "get");

        assertThat(OpenApiSchemas.validate(document, schemaName, body))
                .as("실제 책 상세 본문의 검증 오류")
                .isEmpty();

        ObjectNode withoutSessions = (ObjectNode) body.deepCopy();
        withoutSessions.remove("sessions");
        assertThat(OpenApiSchemas.validate(document, schemaName, withoutSessions))
                .as("sessions를 지운 본문의 검증 오류")
                .isNotEmpty();
    }

    @Test
    @DisplayName(
            "API-03 V11 표시한 문장과 추천 문장이 있는 사진 1장인 세션의 실제 GET /sessions/{sessionId}/review 응답 → 스키마 검증 통과 / 대조: 맨 위 필수 칸(photos)을 지운 본문 → 검증 실패")
    void reviewMatchesSchema() {
        WorkerResults worker = new WorkerResults(dataSource);
        TestUser user = signUp();
        String bookId = SchemaSetup.addBook(user, "되짚어 보기 스키마를 볼 책");
        String sessionId = SchemaSetup.startSession(user, bookId);
        String photoId = SchemaSetup.registerPhoto(user, sessionId);
        SchemaSetup.endSession(user, sessionId);
        worker.standardPhoto(photoId);

        JsonNode body = SchemaSetup.review(user, sessionId);
        assertThat(body.get("photos")).hasSize(1);
        assertThat(body.get("photos").get(0).get("marked")).isNotEmpty();
        assertThat(body.get("photos").get(0).get("recommended")).isNotEmpty();

        ObjectNode document = OpenApiSchemas.document();
        String schemaName = DocumentSchemas.okResponse(document, "/sessions/{sessionId}/review", "get");

        assertThat(OpenApiSchemas.validate(document, schemaName, body))
                .as("실제 되짚어 보기 본문의 검증 오류")
                .isEmpty();

        ObjectNode withoutPhotos = (ObjectNode) body.deepCopy();
        withoutPhotos.remove("photos");
        assertThat(OpenApiSchemas.validate(document, schemaName, withoutPhotos))
                .as("photos를 지운 본문의 검증 오류")
                .isNotEmpty();
    }
}
