package com.chaekmeokja.acceptance.support;

import com.networknt.schema.Error;
import com.networknt.schema.Schema;
import com.networknt.schema.SchemaLocation;
import com.networknt.schema.SchemaRegistry;
import com.networknt.schema.SpecificationVersion;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.Map;
import org.yaml.snakeyaml.Yaml;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;
import tools.jackson.databind.node.ObjectNode;

/**
 * 저장소의 OpenAPI 문서({@code server/openapi.yaml})의 스키마로 실제 응답 본문을 검증한다.
 * <p>
 * 문서는 OpenAPI 3.1이라 스키마가 JSON Schema 2020-12다. 문서 전체를 한 스키마 자원으로 넣고
 * {@code #/components/schemas/<이름>}으로 가리키므로, 스키마 안의 {@code $ref}가 같은 문서 안에서 풀린다.
 * 테스트 작업 폴더는 {@code server/}다.
 */
public final class OpenApiSchemas {

    /** 저장소의 OpenAPI 파일(테스트 작업 폴더 server/ 기준) */
    public static final Path FILE = Path.of("openapi.yaml");

    /** 문서를 넣어 두는 자리의 이름. 실제로 가져오지 않는다 */
    private static final String DOCUMENT_IRI = "https://chaekmeokja-api.jeongseonghun.com/openapi.json";

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private OpenApiSchemas() {}

    /** 저장소의 OpenAPI 파일을 JSON 트리로 읽은 것. 테스트가 고쳐 쓸 수 있게 매번 새로 읽는다 */
    public static ObjectNode document() {
        String yaml;
        try {
            yaml = Files.readString(FILE, StandardCharsets.UTF_8);
        } catch (IOException e) {
            throw new UncheckedIOException("OpenAPI 파일을 읽지 못했다: " + FILE.toAbsolutePath(), e);
        }
        Object root = new Yaml().load(yaml);
        if (!(root instanceof Map<?, ?>)) {
            throw new AssertionError("OpenAPI 파일의 맨 위가 맵이 아니다: " + FILE);
        }
        JsonNode tree = JSON.valueToTree(root);
        return (ObjectNode) tree;
    }

    /** 저장소 문서의 {@code components.schemas.<schemaName>}으로 본문을 검증한 오류 메시지. 통과면 빈 목록 */
    public static List<String> validate(String schemaName, JsonNode body) {
        return validate(document(), schemaName, body);
    }

    /**
     * 이 문서의 {@code components.schemas.<schemaName>}으로 본문을 검증한 오류 메시지. 통과면 빈 목록.
     * 대조군처럼 스키마를 고친 문서로 검증할 때 쓴다({@link #document()}로 받아 고친 것).
     */
    public static List<String> validate(JsonNode document, String schemaName, JsonNode body) {
        JsonNode target = document.path("components").path("schemas").path(schemaName);
        if (!target.isObject()) {
            throw new AssertionError("문서에 components.schemas." + schemaName + "가 없다");
        }
        SchemaRegistry registry = SchemaRegistry.withDefaultDialect(
                SpecificationVersion.DRAFT_2020_12,
                builder -> builder.schemas(Map.of(DOCUMENT_IRI, JSON.writeValueAsString(document))));
        Schema schema = registry.getSchema(SchemaLocation.of(DOCUMENT_IRI + "#/components/schemas/" + schemaName));
        return schema.validate(body).stream().map(Error::toString).toList();
    }
}
