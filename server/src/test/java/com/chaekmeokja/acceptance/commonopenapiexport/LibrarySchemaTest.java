package com.chaekmeokja.acceptance.commonopenapiexport;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 실제 {@code GET /library} 응답이 저장소 OpenAPI 문서의 스키마에 맞고, 필수·null·{@code @JsonInclude(NON_NULL)} 규칙을 문서가 맞게
 * 말한다. 스키마 이름은 문서의 {@code /library} 200 응답에서 읽는다.
 */
class LibrarySchemaTest extends AcceptanceTest {

    @Test
    @DisplayName(
            "API-03 V9 책 1권, 열린 세션 없음, 오늘의 복습 없음일 때 실제 GET /library 응답 → /library 200 스키마 검증 통과 / 대조: readingBookTotal을 지운 본문 → 검증 실패")
    void libraryMatchesSchema() {
        TestUser user = signUp();
        SchemaSetup.addBook(user, "서재 스키마를 볼 책");
        JsonNode body = SchemaSetup.library(user);
        assertThat(body.get("readingBooks")).hasSize(1);
        assertThat(body.path("openSession").isNull() || body.path("openSession").isMissingNode())
                .isTrue();
        assertThat(body.path("todayReview").isNull() || body.path("todayReview").isMissingNode())
                .isTrue();

        ObjectNode document = OpenApiSchemas.document();
        String schemaName = DocumentSchemas.okResponse(document, "/library", "get");

        assertThat(OpenApiSchemas.validate(document, schemaName, body))
                .as("실제 서재 본문의 검증 오류")
                .isEmpty();

        ObjectNode withoutTotal = (ObjectNode) body.deepCopy();
        withoutTotal.remove("readingBookTotal");
        assertThat(OpenApiSchemas.validate(document, schemaName, withoutTotal))
                .as("readingBookTotal을 지운 본문의 검증 오류")
                .isNotEmpty();
    }

    @Test
    @DisplayName("API-03 V14 null이 될 수 없는 칸에 null을 넣은 본문(GET /library의 readingBookTotal: null) → 검증 실패")
    void nullInNonNullableFieldFails() {
        TestUser user = signUp();
        SchemaSetup.addBook(user, "null을 넣어 볼 책");
        JsonNode body = SchemaSetup.library(user);

        ObjectNode document = OpenApiSchemas.document();
        String schemaName = DocumentSchemas.okResponse(document, "/library", "get");

        ObjectNode withNull = (ObjectNode) body.deepCopy();
        withNull.putNull("readingBookTotal");
        assertThat(OpenApiSchemas.validate(document, schemaName, withNull))
                .as("readingBookTotal: null 본문의 검증 오류")
                .isNotEmpty();
    }

    @Test
    @DisplayName(
            "API-03 V15 서재 pending 줄 스키마 → photoCount는 required에 없고 type·sessionId는 있다. 되짚어 보기 줄만 있는 실제 GET /library 응답 → 검증 통과 / 대조: 본문에 없는 칸(suggestionCount)을 required에 넣은 스키마 → 검증 실패")
    void pendingOptionalFields() {
        ObjectNode document = OpenApiSchemas.document();
        String schemaName = DocumentSchemas.okResponse(document, "/library", "get");
        String pendingName = DocumentSchemas.propertyRef(document, schemaName, "pending");
        ObjectNode pending = DocumentSchemas.schema(document, pendingName);

        assertThat(DocumentSchemas.required(pending))
                .as(pendingName + "의 required")
                .contains("type", "sessionId")
                .doesNotContain("photoCount");

        // 되짚어 보기 줄: 사진 한 장을 찍고 끝낸 reviewing 세션
        TestUser user = signUp();
        String bookId = SchemaSetup.addBook(user, "되짚어 볼 서재 책");
        String sessionId = SchemaSetup.startSession(user, bookId);
        SchemaSetup.registerPhoto(user, sessionId);
        SchemaSetup.endSession(user, sessionId);

        JsonNode body = SchemaSetup.library(user);
        assertThat(body.get("pending")).hasSize(1);
        JsonNode row = body.get("pending").get(0);
        assertThat(row.get("type").asString()).isEqualTo("review");
        assertThat(row.get("sessionId").asString()).isEqualTo(sessionId);

        assertThat(OpenApiSchemas.validate(document, schemaName, body))
                .as("되짚어 보기 줄만 있는 서재 본문의 검증 오류")
                .isEmpty();

        ObjectNode stricter = OpenApiSchemas.document();
        DocumentSchemas.addRequired(DocumentSchemas.schema(stricter, pendingName), "suggestionCount");
        assertThat(OpenApiSchemas.validate(stricter, schemaName, body))
                .as("suggestionCount를 required에 넣은 스키마의 검증 오류")
                .isNotEmpty();
    }
}
