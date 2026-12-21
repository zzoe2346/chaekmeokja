package com.chaekmeokja.acceptance.commonopenapiexport;

import java.util.ArrayList;
import java.util.List;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.node.ArrayNode;
import tools.jackson.databind.node.ObjectNode;

/**
 * 저장소 OpenAPI 문서({@code OpenApiSchemas.document()})에서 스키마를 찾고, 대조군을 위해 사본을 고친다. 스키마 이름은 지어내지 않고 문서의 경로와 {@code $ref}에서 읽는다.
 */
final class DocumentSchemas {

    private static final String PREFIX = "#/components/schemas/";

    private DocumentSchemas() {}

    /** {@code paths.<path>.<method>.responses."200"}의 {@code application/json} 스키마가 가리키는 이름 */
    static String okResponse(JsonNode document, String path, String method) {
        JsonNode schema = document.path("paths")
                .path(path)
                .path(method)
                .path("responses")
                .path("200")
                .path("content")
                .path("application/json")
                .path("schema");
        return refName(schema, "paths." + path + "." + method + " 200 응답");
    }

    /** 이 스키마의 {@code properties.<property>}가 배열이면 그 {@code items}, 아니면 그 칸이 가리키는 스키마 이름 */
    static String propertyRef(JsonNode document, String schemaName, String property) {
        JsonNode p = schema(document, schemaName).path("properties").path(property);
        JsonNode target = p.has("items") ? p.get("items") : p;
        return refName(target, schemaName + "." + property);
    }

    /** {@code components.schemas.<schemaName>} */
    static ObjectNode schema(JsonNode document, String schemaName) {
        JsonNode s = document.path("components").path("schemas").path(schemaName);
        if (!s.isObject()) {
            throw new AssertionError("문서에 components.schemas." + schemaName + "가 없다");
        }
        return (ObjectNode) s;
    }

    /** 스키마의 {@code required} 이름들. 없으면 빈 목록 */
    static List<String> required(JsonNode schema) {
        List<String> names = new ArrayList<>();
        schema.path("required").forEach(n -> names.add(n.asString()));
        return names;
    }

    /** 스키마의 {@code required}에 이 이름을 더한다(사본을 고칠 때만) */
    static void addRequired(ObjectNode schema, String name) {
        JsonNode existing = schema.get("required");
        ArrayNode required = existing instanceof ArrayNode a ? a : schema.putArray("required");
        required.add(name);
    }

    /**
     * 이 칸의 null 허용을 뺀다(사본을 고칠 때만): {@code type} 목록에서 {@code "null"}을 지우고, {@code anyOf}·{@code oneOf}에서
     * {@code type: "null"}인 갈래를 지운다.
     */
    static void forbidNull(ObjectNode schema, String property) {
        JsonNode p = schema.path("properties").path(property);
        if (!p.isObject()) {
            throw new AssertionError("스키마에 properties." + property + "가 없다");
        }
        ObjectNode prop = (ObjectNode) p;
        JsonNode type = prop.get("type");
        if (type != null && type.isArray()) {
            List<String> kept = new ArrayList<>();
            type.forEach(t -> {
                if (!"null".equals(t.asString())) {
                    kept.add(t.asString());
                }
            });
            prop.remove("type");
            if (kept.size() == 1) {
                prop.put("type", kept.get(0));
            } else {
                ArrayNode a = prop.putArray("type");
                kept.forEach(a::add);
            }
        }
        for (String key : List.of("anyOf", "oneOf")) {
            JsonNode branches = prop.get(key);
            if (branches instanceof ArrayNode a) {
                for (int i = a.size() - 1; i >= 0; i--) {
                    if ("null".equals(a.get(i).path("type").asString())) {
                        a.remove(i);
                    }
                }
            }
        }
    }

    private static String refName(JsonNode schema, String where) {
        String ref = schema.path("$ref").asString();
        if (ref == null || !ref.startsWith(PREFIX)) {
            throw new AssertionError(where + "에 components.schemas를 가리키는 $ref가 없다: " + schema);
        }
        return ref.substring(PREFIX.length());
    }
}
