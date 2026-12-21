package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * 문서의 공통 에러 응답.
 */
class OpenApiErrorResponseTest extends OpenApiDocs {

    static final String ERROR_REF = "#/components/schemas/ErrorResponse";

    @Test
    @DisplayName(
            "API-02 V7 ErrorResponse → code·message는 필수 string, details는 null 가능. 모든 엔드포인트의 default 응답 → ErrorResponse를 가리킨다")
    void errorResponseSchemaAndDefaults() {
        JsonNode doc = jsonDoc();

        JsonNode error = doc.path("components").path("schemas").path("ErrorResponse");
        assertThat(error.isObject()).as("components.schemas.ErrorResponse가 있다").isTrue();
        assertThat(required(error)).as("ErrorResponse.required").contains("code", "message");
        JsonNode properties = error.path("properties");
        assertThat(types(properties.path("code"))).as("code의 type").isEqualTo(List.of("string"));
        assertThat(types(properties.path("message"))).as("message의 type").isEqualTo(List.of("string"));
        assertThat(types(properties.path("details"))).as("details의 type").contains("object", "null");

        Set<String> endpoints = docEndpoints(doc);
        assertThat(endpoints).as("문서의 엔드포인트").isNotEmpty();
        List<String> wrong = new ArrayList<>();
        for (String endpoint : endpoints) {
            JsonNode content =
                    operation(doc, endpoint).path("responses").path("default").path("content");
            boolean pointsToError = content.isObject()
                    && !content.isEmpty()
                    && content.valueStream()
                            .allMatch(media -> ERROR_REF.equals(
                                    media.path("schema").path("$ref").asString()));
            if (!pointsToError) {
                wrong.add(endpoint);
            }
        }
        assertThat(wrong).as("default 응답이 ErrorResponse를 가리키지 않는 엔드포인트").isEmpty();
    }

    /** 스키마의 {@code type}: 문자열 하나든 배열이든 이름 목록으로 */
    private static List<String> types(JsonNode schema) {
        JsonNode type = schema.path("type");
        if (type.isArray()) {
            return type.valueStream().map(JsonNode::asString).toList();
        }
        if (type.isString()) {
            return List.of(type.asString());
        }
        return List.of();
    }
}
