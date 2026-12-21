package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.OpenApiSchemas;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.core.env.Environment;
import org.springframework.test.context.NestedTestConfiguration;
import org.springframework.test.context.TestPropertySource;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * CAP-08 V8: 앱이 {@code clientOcr}의 모양을 OpenAPI 문서로, 상한을 {@code GET /app-config}의 {@code policies}로 안다
 * (Decisions의 OpenAPI 줄).
 * <p>
 * OpenAPI는 저장소 문서({@code server/openapi.yaml})를 본다. 서버가 만든 문서와 바이트가 같은지는 {@code OpenApiExportTest}가 본다. 스키마
 * 이름은 구현이 정하므로 이름에 기대지 않고 사진 등록 경로에서 {@code $ref}를 따라간다.
 * <p>
 * 상한 대조군 둘:
 * <ul>
 * <li>바깥 클래스: 테스트가 키를 주지 않은 기본 컨텍스트 → 262144, 300, 120, 500</li>
 * <li>{@link Configured}: 넷을 바꾼 컨텍스트 → 바꾼 값. {@code Cap03BlurWarnAppConfigTest}처럼 바깥 설정을 물려받지 않고({@code OVERRIDE}), 컨텍스트가
 * 하나 더 뜨므로 연결 풀을 작게 둔다(캐시된 컨텍스트마다 풀을 잡는다)</li>
 * </ul>
 */
class Cap08ClientOcrAppConfigTest extends AcceptanceTest {

    private static final String MAX_BYTES = "chaekmeokja.policies.photo-client-ocr-max-bytes";

    private static final String MAX_LINES = "chaekmeokja.policies.photo-client-ocr-max-lines";

    private static final String MAX_WORDS = "chaekmeokja.policies.photo-client-ocr-max-words-per-line";

    private static final String MAX_LINE_CHARS = "chaekmeokja.policies.photo-client-ocr-max-line-chars";

    private static final String SCHEMA_PREFIX = "#/components/schemas/";

    private static final JsonMapper JSON = JsonMapper.builder().build();

    @Test
    @DisplayName("CAP-08 V8 OpenAPI 문서의 사진 등록 요청 clientOcr → version·lines·words·box를 가진 스키마 / JsonNode(빈 객체 스키마)가 아님")
    void registerPhotoDocumentsClientOcrShape() {
        JsonNode doc = OpenApiSchemas.document();
        JsonNode requestRef = doc.path("paths")
                .path("/sessions/{sessionId}/photos")
                .path("post")
                .path("requestBody")
                .path("content")
                .path("application/json")
                .path("schema");
        assertThat(requestRef.path("$ref").isString()).as("사진 등록 요청 스키마 참조").isTrue();
        String requestSchemaName = requestRef.path("$ref").asString().substring(SCHEMA_PREFIX.length());
        JsonNode request = doc.path("components").path("schemas").path(requestSchemaName);

        List<String> refs = new ArrayList<>();
        JsonNode clientOcr = follow(doc, request.path("properties").path("clientOcr"), refs);
        assertThat(refs).as("clientOcr가 따라간 참조").noneMatch(ref -> ref.equals(SCHEMA_PREFIX + "JsonNode"));
        assertThat(clientOcr)
                .as("clientOcr 스키마")
                .isNotEqualTo(doc.path("components").path("schemas").path("JsonNode"));
        assertThat(clientOcr.path("properties").has("version"))
                .as("clientOcr.version")
                .isTrue();
        assertThat(clientOcr.path("properties").has("lines"))
                .as("clientOcr.lines")
                .isTrue();
        // JsonNode 스키마의 칸(array, bigDecimal …)이 아니다
        assertThat(clientOcr.path("properties").has("array"))
                .as("JsonNode의 array 칸")
                .isFalse();

        JsonNode line = follow(
                doc,
                follow(doc, clientOcr.path("properties").path("lines"), refs).path("items"),
                refs);
        assertThat(line.path("properties").has("text")).as("lines[].text").isTrue();
        assertThat(line.path("properties").has("box")).as("lines[].box").isTrue();
        assertThat(line.path("properties").has("words")).as("lines[].words").isTrue();

        JsonNode word = follow(
                doc, follow(doc, line.path("properties").path("words"), refs).path("items"), refs);
        assertThat(word.path("properties").has("text")).as("words[].text").isTrue();
        assertThat(word.path("properties").has("box")).as("words[].box").isTrue();

        for (JsonNode box : List.of(
                follow(doc, line.path("properties").path("box"), refs),
                follow(doc, word.path("properties").path("box"), refs))) {
            assertThat(box.path("properties").propertyNames()).as("box 칸").contains("x", "y", "w", "h");
        }

        // 예시 모양의 등록 본문이 문서 스키마에 맞는다
        Map<String, Object> body = new LinkedHashMap<>(PhotoRequests.body(1, 812345));
        body.remove("replacesPhotoId");
        body.put("clientOcr", ClientOcrBodies.valid());
        assertThat(OpenApiSchemas.validate(requestSchemaName, JSON.valueToTree(body)))
                .isEmpty();
    }

    @Test
    @DisplayName(
            "CAP-08 V8 설정 없음 → GET /app-config의 policies 상한 넷 photoClientOcrMaxBytes·MaxLines·MaxWordsPerLine·MaxLineChars가 262144, 300, 120, 500")
    void defaultClientOcrLimits() {
        JsonNode body = expectJson(api().get().uri("/app-config").exchange(), 200);
        JsonNode policies = body.get("policies");

        expectInteger(policies, "photoClientOcrMaxBytes", 262144);
        expectInteger(policies, "photoClientOcrMaxLines", 300);
        expectInteger(policies, "photoClientOcrMaxWordsPerLine", 120);
        expectInteger(policies, "photoClientOcrMaxLineChars", 500);

        JsonNode doc = OpenApiSchemas.document();
        JsonNode documented = follow(
                doc,
                doc.path("components")
                        .path("schemas")
                        .path("AppConfigResponse")
                        .path("properties")
                        .path("policies"),
                new ArrayList<>());
        for (String name : List.of(
                "photoClientOcrMaxBytes",
                "photoClientOcrMaxLines",
                "photoClientOcrMaxWordsPerLine",
                "photoClientOcrMaxLineChars")) {
            assertThat(documented.path("properties").path(name).path("type").toString())
                    .as("문서의 " + name)
                    .contains("\"integer\"");
        }
        assertThat(OpenApiSchemas.validate("AppConfigResponse", body)).isEmpty();
    }

    @Nested
    @NestedTestConfiguration(NestedTestConfiguration.EnclosingConfiguration.OVERRIDE)
    // 컨텍스트가 하나 더 떠도 테스트 DB 연결(상한 100)을 쥐고 있지 않게, 쉬는 연결을 남기지 않는다
    @TestPropertySource(
            properties = {
                MAX_BYTES + "=128KB",
                MAX_LINES + "=200",
                MAX_WORDS + "=80",
                MAX_LINE_CHARS + "=400",
                "spring.datasource.hikari.maximum-pool-size=1",
                "spring.datasource.hikari.minimum-idle=0",
                "spring.datasource.hikari.idle-timeout=10000"
            })
    class Configured extends AcceptanceTest {

        @Autowired
        private Environment environment;

        @Test
        @DisplayName("CAP-08 V8 설정을 128KB, 200, 80, 400으로 바꾸면 → GET /app-config의 상한 넷이 131072, 200, 80, 400")
        void configuredClientOcrLimits() {
            assertThat(environment.getProperty(MAX_BYTES)).as(MAX_BYTES).isEqualTo("128KB");
            assertThat(environment.getProperty(MAX_LINES, Integer.class))
                    .as(MAX_LINES)
                    .isEqualTo(200);
            assertThat(environment.getProperty(MAX_WORDS, Integer.class))
                    .as(MAX_WORDS)
                    .isEqualTo(80);
            assertThat(environment.getProperty(MAX_LINE_CHARS, Integer.class))
                    .as(MAX_LINE_CHARS)
                    .isEqualTo(400);

            JsonNode policies =
                    expectJson(api().get().uri("/app-config").exchange(), 200).get("policies");

            expectInteger(policies, "photoClientOcrMaxBytes", 131072);
            expectInteger(policies, "photoClientOcrMaxLines", 200);
            expectInteger(policies, "photoClientOcrMaxWordsPerLine", 80);
            expectInteger(policies, "photoClientOcrMaxLineChars", 400);
        }
    }

    private static void expectInteger(JsonNode policies, String name, long expected) {
        assertThat(policies.has(name)).as("policies." + name).isTrue();
        assertThat(policies.get(name).isIntegralNumber())
                .as("policies." + name + " 정수")
                .isTrue();
        assertThat(policies.get(name).asLong()).as("policies." + name).isEqualTo(expected);
    }

    /**
     * {@code $ref}를 따라가고, {@code anyOf}·{@code oneOf}·{@code allOf}(null 갈래가 붙은 칸)면 null이 아닌 갈래로 들어간 스키마. 따라간 참조는
     * {@code refs}에 모은다.
     */
    private static JsonNode follow(JsonNode doc, JsonNode schema, List<String> refs) {
        JsonNode current = schema;
        for (int depth = 0; depth < 10; depth++) {
            if (current.has("$ref")) {
                String ref = current.get("$ref").asString();
                assertThat(ref).as("스키마 참조").startsWith(SCHEMA_PREFIX);
                refs.add(ref);
                current = doc.path("components").path("schemas").path(ref.substring(SCHEMA_PREFIX.length()));
                continue;
            }
            JsonNode branch = null;
            for (String combinator : List.of("anyOf", "oneOf", "allOf")) {
                if (current.path(combinator).isArray()) {
                    for (JsonNode candidate : current.path(combinator)) {
                        if (!"null".equals(candidate.path("type").asString(""))) {
                            branch = candidate;
                            break;
                        }
                    }
                }
                if (branch != null) {
                    break;
                }
            }
            if (branch == null) {
                return current;
            }
            current = branch;
        }
        throw new AssertionError("스키마 참조가 너무 깊다: " + schema);
    }
}
