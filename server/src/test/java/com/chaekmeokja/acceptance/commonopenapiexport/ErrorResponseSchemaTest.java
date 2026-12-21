package com.chaekmeokja.acceptance.commonopenapiexport;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiAssertions;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import com.chaekmeokja.acceptance.support.TestUser;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 실제 에러 응답이 저장소 OpenAPI 문서의 {@code ErrorResponse} 스키마에 맞는다.
 */
class ErrorResponseSchemaTest extends AcceptanceTest {

    @Test
    @DisplayName("API-02 V8 실제 GET /books/{없는 ID} 응답(404) → ErrorResponse 스키마 검증 통과 / 대조: code를 지운 같은 본문 → 검증 실패")
    void notFoundBodyMatchesErrorResponse() {
        TestUser user = signUp();

        JsonNode body = ApiAssertions.expectJson(
                user.api()
                        .get()
                        .uri("/books/{bookId}", "bk_00000000000000000000")
                        .exchange(),
                404);

        assertThat(OpenApiSchemas.validate("ErrorResponse", body))
                .as("실제 404 본문의 검증 오류")
                .isEmpty();

        ObjectNode withoutCode = (ObjectNode) body.deepCopy();
        withoutCode.remove("code");
        assertThat(OpenApiSchemas.validate("ErrorResponse", withoutCode))
                .as("code를 지운 본문의 검증 오류")
                .isNotEmpty();
    }
}
