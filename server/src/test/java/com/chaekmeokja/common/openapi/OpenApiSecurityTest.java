package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.common.web.PublicApi;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.web.method.HandlerMethod;
import tools.jackson.databind.JsonNode;

/**
 * 문서의 인증 방식.
 * <p>
 * 엔드포인트의 인증은 OpenAPI 규칙대로 본다: operation에 {@code security}가 있으면 그것, 없으면 문서 맨 위의 {@code security}.
 */
class OpenApiSecurityTest extends OpenApiDocs {

    @Test
    @DisplayName("API-01 V3 로그인·갱신·앱 설정의 security → [] / 대조: GET /me, GET /library → bearerAuth")
    void publicEndpointsHaveNoSecurity() {
        JsonNode doc = jsonDoc();

        for (String endpoint : List.of("POST /auth/{provider}/login", "POST /auth/refresh", "GET /app-config")) {
            JsonNode security = effectiveSecurity(doc, endpoint);
            assertThat(security.isArray() && security.isEmpty())
                    .as(endpoint + "의 security는 [] (받은 값: " + security + ")")
                    .isTrue();
        }

        for (String endpoint : List.of("GET /me", "GET /library")) {
            JsonNode security = effectiveSecurity(doc, endpoint);
            assertThat(schemeNames(security))
                    .as(endpoint + "의 security (받은 값: " + security + ")")
                    .isEqualTo(List.of("bearerAuth"));
        }
    }

    @Test
    @DisplayName(
            "API-01 V4 components.securitySchemes.bearerAuth → type http, scheme bearer, bearerFormat JWT. GET /me가 가리키는 이름이 이것이다")
    void bearerSchemeIsJwt() {
        JsonNode doc = jsonDoc();

        JsonNode bearer = doc.path("components").path("securitySchemes").path("bearerAuth");
        assertThat(bearer.isObject())
                .as("components.securitySchemes.bearerAuth가 있다")
                .isTrue();
        assertThat(bearer.path("type").asString()).isEqualTo("http");
        assertThat(bearer.path("scheme").asString()).isEqualTo("bearer");
        assertThat(bearer.path("bearerFormat").asString()).isEqualTo("JWT");

        List<String> meSchemes = schemeNames(effectiveSecurity(doc, "GET /me"));
        assertThat(meSchemes).isEqualTo(List.of("bearerAuth"));
        assertThat(doc.path("components").path("securitySchemes").has(meSchemes.get(0)))
                .as("GET /me가 가리키는 보안 방식이 components.securitySchemes에 있다")
                .isTrue();
    }

    @Test
    @DisplayName("API-01 V6 @PublicApi가 붙은 메서드 수 = 문서에서 security: []인 엔드포인트 수")
    void publicApiCountMatchesOpenEndpoints() {
        JsonNode doc = jsonDoc();
        Map<String, HandlerMethod> server = serverEndpoints();

        Set<String> publicMethods = new HashSet<>();
        for (HandlerMethod handler : server.values()) {
            if (handler.hasMethodAnnotation(PublicApi.class)
                    || handler.getBeanType().isAnnotationPresent(PublicApi.class)) {
                publicMethods.add(handler.getMethod().toGenericString());
            }
        }

        Set<String> openEndpoints = new TreeSet<>();
        for (String endpoint : docEndpoints(doc)) {
            JsonNode security = effectiveSecurity(doc, endpoint);
            if (security.isArray() && security.isEmpty()) {
                openEndpoints.add(endpoint);
            }
        }

        assertThat(publicMethods).as("@PublicApi 메서드(로그인·갱신·앱 설정 등)").hasSizeGreaterThanOrEqualTo(3);
        assertThat(openEndpoints).as("문서에서 security: []인 엔드포인트").hasSize(publicMethods.size());
    }

    /** operation의 {@code security}, 없으면 문서 맨 위의 {@code security}. 둘 다 없으면 빈 노드(missing) */
    static JsonNode effectiveSecurity(JsonNode doc, String endpoint) {
        JsonNode operation = operation(doc, endpoint);
        assertThat(operation.isObject()).as(endpoint + "가 문서에 있다").isTrue();
        JsonNode own = operation.get("security");
        if (own != null) {
            return own;
        }
        return doc.path("security");
    }

    /** security 요구 목록의 보안 방식 이름들(요구 순서대로) */
    static List<String> schemeNames(JsonNode security) {
        if (!security.isArray()) {
            return List.of();
        }
        return security.valueStream()
                .flatMap(requirement -> requirement.propertyStream().map(Map.Entry::getKey))
                .toList();
    }
}
