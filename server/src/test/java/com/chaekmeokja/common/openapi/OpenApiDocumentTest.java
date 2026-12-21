package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.core.MethodParameter;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.method.HandlerMethod;
import tools.jackson.databind.JsonNode;

/**
 * 문서의 엔드포인트 목록·요청·응답·모양.
 */
class OpenApiDocumentTest extends OpenApiDocs {

    @Test
    @DisplayName("API-01 V1 문서의 (메서드, 경로) 집합과 서버 핸들러 매핑(/error·/actuator 뺌) → 같다 / 대조: 하나를 뺀 집합 → 그 경로를 대며 실패")
    void documentListsExactlyTheServerEndpoints() {
        Set<String> server = new TreeSet<>(serverEndpoints().keySet());
        Set<String> doc = docEndpoints(jsonDoc());

        assertThat(server)
                .as("서버 엔드포인트(문서 경로 꼴)")
                .contains(
                        "GET /app-config",
                        "POST /auth/{provider}/login",
                        "POST /auth/refresh",
                        "POST /sessions/{sessionId}/end");
        assertSameEndpoints(server, doc);

        Set<String> oneMissing = new TreeSet<>(server);
        oneMissing.remove("GET /app-config");
        assertThatThrownBy(() -> assertSameEndpoints(oneMissing, doc))
                .isInstanceOf(AssertionError.class)
                .hasMessageContaining("GET /app-config");
    }

    @Test
    @DisplayName("API-01 V2 본문을 받는 POST·PUT·PATCH는 requestBody 스키마가, 모든 엔드포인트는 2xx 응답이 있다 → 빠진 엔드포인트 0개")
    void everyEndpointHasRequestAndResponseShape() {
        JsonNode doc = jsonDoc();
        Map<String, HandlerMethod> server = serverEndpoints();

        List<String> missingBody = new ArrayList<>();
        List<String> missing2xx = new ArrayList<>();
        int bodyEndpoints = 0;
        for (Map.Entry<String, HandlerMethod> entry : server.entrySet()) {
            String endpoint = entry.getKey();
            JsonNode operation = operation(doc, endpoint);
            if (takesBody(endpoint, entry.getValue())) {
                bodyEndpoints++;
                JsonNode content = operation.path("requestBody").path("content");
                boolean hasSchema = content.isObject() && content.valueStream().anyMatch(media -> media.has("schema"));
                if (!hasSchema) {
                    missingBody.add(endpoint);
                }
            }
            boolean has2xx = operation.path("responses").isObject()
                    && operation
                            .path("responses")
                            .propertyStream()
                            .anyMatch(response -> response.getKey().startsWith("2"));
            if (!has2xx) {
                missing2xx.add(endpoint);
            }
        }

        assertThat(bodyEndpoints).as("본문을 받는 엔드포인트가 있다(로그인·갱신·세션 끝내기 등)").isGreaterThanOrEqualTo(3);
        assertThat(missingBody).as("requestBody 스키마가 없는 엔드포인트").isEmpty();
        assertThat(missing2xx).as("2xx 응답이 없는 엔드포인트").isEmpty();
    }

    @Test
    @DisplayName(
            "API-01 V5 요청 본문 required: 로그인 → [token], 갱신 → [refreshToken] / 대조: POST /sessions/{sessionId}/end → required 없음")
    void requestBodyRequiredFollowsValidation() {
        JsonNode doc = jsonDoc();

        JsonNode login = requestBodySchema(doc, "POST /auth/{provider}/login");
        assertThat(required(login)).isEqualTo(List.of("token"));
        JsonNode refresh = requestBodySchema(doc, "POST /auth/refresh");
        assertThat(required(refresh)).isEqualTo(List.of("refreshToken"));

        JsonNode change = requestBodySchema(doc, "POST /sessions/{sessionId}/end");
        assertThat(change.path("properties").isObject()
                        && !change.path("properties").isEmpty())
                .as("POST /sessions/{sessionId}/end 본문 스키마에 칸이 있다")
                .isTrue();
        assertThat(required(change)).isEmpty();
    }

    @Test
    @DisplayName("API-04 V17 같은 코드로 문서를 두 번 만든다 → 두 번의 바이트가 같다")
    void sameCodeGivesSameBytes() {
        byte[] first = yamlDoc();
        byte[] again = yamlDoc();
        assertThat(again).as("같은 서버에서 다시 받은 문서").isEqualTo(first);

        // 따로 띄운 서버가 처음부터 다시 만든 문서
        var other = contextOf(SecondBuild.class);
        byte[] rebuilt = yamlDoc(rootClient(portOf(other), accessToken()));
        assertThat(rebuilt).as("따로 띄운 서버가 만든 문서").isEqualTo(first);
    }

    @Test
    @DisplayName(
            "API-04 V18 servers → [{url: https://chaekmeokja-api.jeongseonghun.com/v1}], info.version → v1, /v1·/error·/actuator 경로 0개, 경로·스키마·속성 키가 이름순")
    @SuppressWarnings("unchecked")
    void documentShape() {
        Map<String, Object> doc = parseYaml(yamlDoc());

        assertThat(doc.get("servers"))
                .isEqualTo(List.of(Map.of("url", "https://chaekmeokja-api.jeongseonghun.com/v1")));
        assertThat(((Map<String, Object>) doc.get("info")).get("version")).isEqualTo("v1");

        Map<String, Object> paths = (Map<String, Object>) doc.get("paths");
        assertThat(paths).as("paths").isNotEmpty();
        assertThat(paths.keySet())
                .filteredOn(path -> path.startsWith("/v1") || path.startsWith("/error") || path.startsWith("/actuator"))
                .isEmpty();

        assertThat(new ArrayList<>(paths.keySet())).as("경로 순서").isSorted();
        Map<String, Object> schemas =
                (Map<String, Object>) ((Map<String, Object>) doc.get("components")).get("schemas");
        assertThat(schemas).as("components.schemas").isNotEmpty();
        assertThat(new ArrayList<>(schemas.keySet())).as("스키마 순서").isSorted();

        List<String> unsorted = new ArrayList<>();
        collectUnsortedProperties(doc, "", unsorted);
        assertThat(unsorted).as("properties 키가 이름순이 아닌 곳").isEmpty();
    }

    /** 두 집합이 다르면 빠진 쪽과 남는 쪽의 엔드포인트를 이름으로 대며 실패한다 */
    static void assertSameEndpoints(Set<String> server, Set<String> doc) {
        Set<String> notInDoc = new TreeSet<>(server);
        notInDoc.removeAll(doc);
        Set<String> notInServer = new TreeSet<>(doc);
        notInServer.removeAll(server);
        if (!notInDoc.isEmpty() || !notInServer.isEmpty()) {
            throw new AssertionError("문서에 없는 서버 엔드포인트: " + notInDoc + ", 서버에 없는 문서 엔드포인트: " + notInServer);
        }
    }

    private static boolean takesBody(String endpoint, HandlerMethod handler) {
        if (!(endpoint.startsWith("POST ") || endpoint.startsWith("PUT ") || endpoint.startsWith("PATCH "))) {
            return false;
        }
        for (MethodParameter parameter : handler.getMethodParameters()) {
            if (parameter.hasParameterAnnotation(RequestBody.class)) {
                return true;
            }
        }
        return false;
    }

    @SuppressWarnings("unchecked")
    private static void collectUnsortedProperties(Object node, String where, List<String> unsorted) {
        if (node instanceof Map<?, ?> map) {
            for (Map.Entry<?, ?> entry : map.entrySet()) {
                String key = String.valueOf(entry.getKey());
                if (key.equals("properties") && entry.getValue() instanceof Map<?, ?> properties) {
                    List<String> names = new ArrayList<>();
                    ((Map<Object, Object>) properties).keySet().forEach(name -> names.add(String.valueOf(name)));
                    List<String> sorted = new ArrayList<>(names);
                    sorted.sort(null);
                    if (!names.equals(sorted)) {
                        unsorted.add(where + "/properties " + names);
                    }
                }
                collectUnsortedProperties(entry.getValue(), where + "/" + key, unsorted);
            }
        } else if (node instanceof List<?> list) {
            for (int i = 0; i < list.size(); i++) {
                collectUnsortedProperties(list.get(i), where + "/" + i, unsorted);
            }
        }
    }

    /**
     * V17의 두 번째 빌드: {@link OpenApiDocs}와 같은 설정이라 캐시된 같은 컨텍스트를 쓴다(컨텍스트를 더 띄우면 테스트 JVM 힙이 넘친다).
     * 문서 주소는 캐시를 꺼 두어(springdoc.cache.disabled) 요청마다 문서를 처음부터 다시 만든다. 그렇게 캐시를 끈 문서 주소가 다시 만든 문서다.
     * 테스트 메서드가 없어 JUnit이 돌리지 않는다. {@link #contextOf(Class)}로만 쓴다.
     */
    static class SecondBuild extends OpenApiDocs {}
}
