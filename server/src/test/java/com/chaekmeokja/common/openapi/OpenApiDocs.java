package com.chaekmeokja.common.openapi;

import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.ApplicationContext;
import org.springframework.test.context.TestContextManager;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.client.RestTestClient;
import org.springframework.web.bind.annotation.RequestMethod;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.mvc.method.RequestMappingInfo;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;
import org.yaml.snakeyaml.Yaml;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * OpenAPI 문서 테스트의 바탕.
 * <p>
 * 문서 주소(springdoc)는 운영에서 꺼져 있고 문서 테스트에서만 켠다. 문서는 springdoc 클래스를 부르지 않고 HTTP로 받는다:
 * 로그인한 사용자의 토큰으로 {@code GET /v3/api-docs}(JSON)와 {@code GET /v3/api-docs.yaml}(파일과 같은 바이트).
 * 문서 주소는 우리 컨트롤러가 아니라 {@code /v1} 밖에 있다.
 * <p>
 * 설정이 달라 컨텍스트가 하나 더 뜬다. 연결 풀은 작게(2) 둔다(캐시된 컨텍스트마다 풀을 잡는다).
 * 하위 클래스는 설정을 더하지 않는다(컨텍스트가 갈라진다).
 */
@TestPropertySource(properties = {"springdoc.api-docs.enabled=true", "spring.datasource.hikari.maximum-pool-size=2"})
abstract class OpenApiDocs extends AcceptanceTest {

    static final String DOCS_JSON = "/v3/api-docs";

    static final String DOCS_YAML = "/v3/api-docs.yaml";

    static final Set<String> HTTP_METHODS = Set.of("get", "put", "post", "delete", "patch", "head", "options", "trace");

    static final JsonMapper JSON = JsonMapper.builder().build();

    @LocalServerPort
    private int port;

    @Autowired
    @Qualifier("requestMappingHandlerMapping")
    private RequestMappingHandlerMapping handlerMapping;

    private TestUser user;

    @BeforeEach
    void signUpDocsReader() {
        user = signUp();
    }

    /** 이 컨텍스트(문서 켬)의 서버 뿌리 주소({@code /v1} 없음)에 로그인한 토큰을 단 클라이언트 */
    final RestTestClient docsClient() {
        return rootClient(port, user.accessToken());
    }

    final String accessToken() {
        return user.accessToken();
    }

    static RestTestClient rootClient(int port, String accessToken) {
        return RestTestClient.bindToServer()
                .baseUrl("http://localhost:" + port)
                .defaultHeader("Authorization", "Bearer " + accessToken)
                .build();
    }

    final JsonNode jsonDoc() {
        byte[] body = docsClient()
                .get()
                .uri(DOCS_JSON)
                .exchange()
                .expectStatus()
                .isOk()
                .expectBody(byte[].class)
                .returnResult()
                .getResponseBody();
        assertThat(body).as("GET /v3/api-docs 본문").isNotNull();
        return JSON.readTree(body);
    }

    final byte[] yamlDoc() {
        return yamlDoc(docsClient());
    }

    static byte[] yamlDoc(RestTestClient client) {
        byte[] body = client.get()
                .uri(DOCS_YAML)
                .exchange()
                .expectStatus()
                .isOk()
                .expectBody(byte[].class)
                .returnResult()
                .getResponseBody();
        assertThat(body).as("GET /v3/api-docs.yaml 본문").isNotNull().isNotEmpty();
        return body;
    }

    @SuppressWarnings("unchecked")
    static Map<String, Object> parseYaml(byte[] yaml) {
        Object root = new Yaml().load(new String(yaml, StandardCharsets.UTF_8));
        assertThat(root).as("YAML 문서의 맨 위는 맵").isInstanceOf(Map.class);
        return (Map<String, Object>) root;
    }

    /**
     * 서버 핸들러 매핑의 엔드포인트("METHOD /경로", 경로는 {@code /v1}을 뗀 것)와 그 핸들러.
     * {@code /error}, {@code /actuator/**}, springdoc 자신의 핸들러는 뺀다.
     */
    final Map<String, HandlerMethod> serverEndpoints() {
        Map<String, HandlerMethod> endpoints = new TreeMap<>();
        for (Map.Entry<RequestMappingInfo, HandlerMethod> entry :
                handlerMapping.getHandlerMethods().entrySet()) {
            HandlerMethod handler = entry.getValue();
            if (handler.getBeanType().getPackageName().startsWith("org.springdoc")) {
                continue;
            }
            RequestMappingInfo info = entry.getKey();
            Set<RequestMethod> methods = info.getMethodsCondition().getMethods();
            for (String pattern : info.getPatternValues()) {
                if (isExcluded(pattern)) {
                    continue;
                }
                String path = pattern.startsWith("/v1/") ? pattern.substring("/v1".length()) : pattern;
                if (methods.isEmpty()) {
                    endpoints.put("ANY " + path, handler);
                }
                for (RequestMethod method : methods) {
                    endpoints.put(method.name() + " " + path, handler);
                }
            }
        }
        return endpoints;
    }

    private static boolean isExcluded(String path) {
        return path.equals("/error")
                || path.startsWith("/error/")
                || path.equals("/actuator")
                || path.startsWith("/actuator/");
    }

    /** 문서의 엔드포인트("METHOD /경로") */
    static Set<String> docEndpoints(JsonNode doc) {
        Set<String> endpoints = new TreeSet<>();
        JsonNode paths = doc.get("paths");
        assertThat(paths).as("문서의 paths").isNotNull();
        for (Map.Entry<String, JsonNode> path : paths.properties()) {
            for (String name : path.getValue().propertyNames()) {
                if (HTTP_METHODS.contains(name)) {
                    endpoints.add(name.toUpperCase() + " " + path.getKey());
                }
            }
        }
        return endpoints;
    }

    /** 문서의 한 엔드포인트("METHOD /경로")의 operation */
    static JsonNode operation(JsonNode doc, String endpoint) {
        String[] parts = endpoint.split(" ", 2);
        JsonNode path = doc.path("paths").path(parts[1]);
        return path.path(parts[0].toLowerCase());
    }

    /** {@code $ref}면 {@code components.schemas}에서 찾아 돌려준다 */
    static JsonNode resolve(JsonNode doc, JsonNode schema) {
        JsonNode ref = schema.get("$ref");
        if (ref == null) {
            return schema;
        }
        String prefix = "#/components/schemas/";
        String value = ref.asString();
        assertThat(value).as("스키마 참조").startsWith(prefix);
        return doc.path("components").path("schemas").path(value.substring(prefix.length()));
    }

    /** 요청 본문의 JSON 스키마(참조를 따라간 것) */
    static JsonNode requestBodySchema(JsonNode doc, String endpoint) {
        JsonNode schema = operation(doc, endpoint)
                .path("requestBody")
                .path("content")
                .path("application/json")
                .path("schema");
        assertThat(schema.isMissingNode())
                .as(endpoint + "의 requestBody application/json 스키마")
                .isFalse();
        return resolve(doc, schema);
    }

    static List<String> required(JsonNode schema) {
        JsonNode required = schema.get("required");
        if (required == null) {
            return List.of();
        }
        return required.valueStream().map(JsonNode::asString).toList();
    }

    /**
     * 이 설정 클래스로 캐시된(없으면 새로 띄운) 스프링 컨텍스트. 한 테스트에서 설정이 다른 두 서버를 맞대 볼 때 쓴다.
     * 테스트 컨텍스트 캐시를 거치므로 닫지 않고, 다른 테스트와 같은 설정이면 같은 컨텍스트를 쓴다.
     */
    static ApplicationContext contextOf(Class<?> configuration) {
        return new TestContextManager(configuration).getTestContext().getApplicationContext();
    }

    static int portOf(ApplicationContext context) {
        String port = context.getEnvironment().getProperty("local.server.port");
        assertThat(port).as("띄운 서버의 포트").isNotNull();
        return Integer.parseInt(port);
    }
}
