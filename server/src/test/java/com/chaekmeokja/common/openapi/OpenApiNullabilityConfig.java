package com.chaekmeokja.common.openapi;

import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.Operation;
import io.swagger.v3.oas.models.media.Content;
import io.swagger.v3.oas.models.media.JsonSchema;
import io.swagger.v3.oas.models.media.Schema;
import java.lang.reflect.RecordComponent;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.HashMap;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import org.jspecify.annotations.Nullable;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.beans.factory.config.BeanDefinition;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.ClassPathScanningCandidateComponentProvider;
import org.springframework.context.annotation.Configuration;
import org.springframework.util.ClassUtils;

/**
 * 응답 스키마의 필수와 null.
 * <ul>
 * <li>응답 record의 모든 칸은 {@code required}다.</li>
 * <li>{@link Nullable}이 붙은 칸은 {@code type: [<타입>, "null"]}이다({@code $ref} 칸은 {@code anyOf}에 null 갈래).</li>
 * <li>{@code @JsonInclude(NON_NULL)}(record나 칸)이고 {@link Nullable}인 칸은 값이 없으면 키가 없으니 {@code required}가 아니고
 * null도 아니다.</li>
 * </ul>
 * 요청 본문 스키마는 건드리지 않는다(springdoc이 {@code @NotNull}·{@code @NotBlank}로 정한다). {@link OpenApiConfig}처럼 문서
 * 테스트가 api-docs를 켤 때만 쓴다.
 */
@Configuration(proxyBeanMethods = false)
// swagger 모델이 제네릭 없는 Schema·Map<String, Schema>를 돌려줘 피할 수 없다
@SuppressWarnings({"rawtypes", "unchecked"})
@ConditionalOnProperty(name = "springdoc.api-docs.enabled", havingValue = "true")
class OpenApiNullabilityConfig {

    private static final String BASE_PACKAGE = "com.chaekmeokja";

    private static final String REF_PREFIX = "#/components/schemas/";

    @Bean
    OpenApiCustomizer responseRequiredAndNull() {
        return openApi -> {
            Map<String, Schema> schemas = openApi.getComponents().getSchemas();
            Map<String, Class<?>> records = recordsBySchemaName(schemas.keySet());
            Set<String> requests = reachable(schemas, refs(openApi, true));
            Set<String> responses = reachable(schemas, refs(openApi, false));
            responses.removeAll(requests);
            responses.remove(OpenApiSecurityConfig.ERROR_RESPONSE);
            for (String name : responses) {
                Class<?> type = records.get(name);
                if (type != null) {
                    apply(schemas.get(name), type);
                }
            }
        };
    }

    private static void apply(Schema<?> schema, Class<?> record) {
        Map<String, Schema> properties = schema.getProperties();
        if (properties == null) {
            return;
        }
        boolean recordOmitsNull = omitsNull(record.getAnnotation(JsonInclude.class));
        List<String> required = new ArrayList<>();
        for (RecordComponent component : record.getRecordComponents()) {
            String name = component.getName();
            Schema<?> property = properties.get(name);
            if (property == null) {
                continue;
            }
            boolean nullable = component.getAnnotatedType().isAnnotationPresent(Nullable.class);
            // 칸에 붙인 @JsonInclude는 RECORD_COMPONENT 대상이 아니라 접근자·필드로 옮겨 간다. Jackson처럼 접근자에서도 본다
            boolean omitsNull = recordOmitsNull
                    || omitsNull(component.getAnnotation(JsonInclude.class))
                    || omitsNull(component.getAccessor().getAnnotation(JsonInclude.class));
            if (nullable && omitsNull) {
                continue;
            }
            required.add(name);
            if (nullable) {
                properties.put(name, orNull(property));
            }
        }
        schema.setRequired(required.isEmpty() ? null : required);
    }

    private static boolean omitsNull(JsonInclude include) {
        return include != null
                && include.value() != JsonInclude.Include.ALWAYS
                && include.value() != JsonInclude.Include.USE_DEFAULTS;
    }

    /** null도 받는 스키마. 참조면 anyOf에 null 갈래를 더하고, 아니면 type 목록에 "null"을 더한다 */
    private static Schema<?> orNull(Schema<?> property) {
        if (property.get$ref() != null) {
            return new JsonSchema()
                    .anyOf(List.of(
                            new JsonSchema().$ref(property.get$ref()),
                            new JsonSchema().types(new LinkedHashSet<>(List.of("null")))));
        }
        Set<String> types = new LinkedHashSet<>(property.getTypes() == null ? Set.of() : property.getTypes());
        types.add("null");
        property.setTypes(types);
        return property;
    }

    /** 요청 본문(requests) 또는 2xx 응답이 바로 가리키는 스키마 이름 */
    private static Set<String> refs(OpenAPI openApi, boolean requests) {
        Set<String> names = new LinkedHashSet<>();
        openApi.getPaths()
                .values()
                .forEach(item -> item.readOperations().forEach(op -> {
                    for (Content content : contents(op, requests)) {
                        content.values().forEach(media -> collect(media.getSchema(), names));
                    }
                }));
        return names;
    }

    private static List<Content> contents(Operation op, boolean requests) {
        List<Content> contents = new ArrayList<>();
        if (requests) {
            if (op.getRequestBody() != null && op.getRequestBody().getContent() != null) {
                contents.add(op.getRequestBody().getContent());
            }
            return contents;
        }
        op.getResponses().forEach((status, response) -> {
            if (status.startsWith("2") && response.getContent() != null) {
                contents.add(response.getContent());
            }
        });
        return contents;
    }

    /** 이름에서 시작해 참조를 따라 닿는 스키마 이름 모두 */
    private static Set<String> reachable(Map<String, Schema> schemas, Set<String> start) {
        Set<String> seen = new LinkedHashSet<>();
        Deque<String> todo = new ArrayDeque<>(start);
        while (!todo.isEmpty()) {
            String name = todo.pop();
            if (!seen.add(name) || !schemas.containsKey(name)) {
                continue;
            }
            Set<String> next = new LinkedHashSet<>();
            collect(schemas.get(name), next);
            todo.addAll(next);
        }
        return seen;
    }

    /** 스키마 안의 참조 이름(속성, 배열 원소, anyOf·oneOf·allOf) */
    private static void collect(Schema<?> schema, Set<String> names) {
        if (schema == null) {
            return;
        }
        if (schema.get$ref() != null && schema.get$ref().startsWith(REF_PREFIX)) {
            names.add(schema.get$ref().substring(REF_PREFIX.length()));
        }
        collect(schema.getItems(), names);
        if (schema.getProperties() != null) {
            schema.getProperties().values().forEach(p -> collect(p, names));
        }
        for (List<Schema> group : groups(schema)) {
            group.forEach(s -> collect(s, names));
        }
        if (schema.getAdditionalProperties() instanceof Schema<?> extra) {
            collect(extra, names);
        }
    }

    private static List<List<Schema>> groups(Schema<?> schema) {
        List<List<Schema>> groups = new ArrayList<>();
        for (List<Schema> group : new List[] {schema.getAnyOf(), schema.getOneOf(), schema.getAllOf()}) {
            if (group != null) {
                groups.add(group);
            }
        }
        return groups;
    }

    /**
     * 스키마 이름 → record 타입. 이름은 {@link OpenApiConfig.NestedTypeNameResolver}와 같은 규칙으로 짓는다. 제네릭 record
     * ({@code CursorPage<T>})는 원소 이름이 뒤에 붙으므로({@code CursorPageHighlightItem}) 앞 이름으로 맞춘다.
     */
    private static Map<String, Class<?>> recordsBySchemaName(Set<String> schemaNames) {
        Map<String, Class<?>> byName = new HashMap<>();
        List<Class<?>> generics = new ArrayList<>();
        for (Class<?> type : mainRecords()) {
            String name = schemaName(type);
            if (type.getTypeParameters().length > 0) {
                generics.add(type);
            } else if (schemaNames.contains(name)) {
                byName.put(name, type);
            }
        }
        for (String schemaName : schemaNames) {
            if (byName.containsKey(schemaName)) {
                continue;
            }
            for (Class<?> generic : generics) {
                if (schemaName.startsWith(schemaName(generic))) {
                    byName.put(schemaName, generic);
                }
            }
        }
        return byName;
    }

    private static String schemaName(Class<?> type) {
        Class<?> outer = type.getEnclosingClass();
        return outer == null ? type.getSimpleName() : schemaName(outer) + type.getSimpleName();
    }

    /** 서버 코드(테스트 밖)의 record */
    private static List<Class<?>> mainRecords() {
        ClassPathScanningCandidateComponentProvider scanner = new ClassPathScanningCandidateComponentProvider(false) {
            @Override
            protected boolean isCandidateComponent(
                    org.springframework.beans.factory.annotation.AnnotatedBeanDefinition definition) {
                return true;
            }
        };
        scanner.addIncludeFilter((reader, factory) ->
                "java.lang.Record".equals(reader.getClassMetadata().getSuperClassName()));
        List<Class<?>> records = new ArrayList<>();
        for (BeanDefinition definition : scanner.findCandidateComponents(BASE_PACKAGE)) {
            Class<?> type = ClassUtils.resolveClassName(
                    definition.getBeanClassName(), OpenApiNullabilityConfig.class.getClassLoader());
            String location =
                    String.valueOf(type.getProtectionDomain().getCodeSource().getLocation());
            if (!location.contains("/test/")) {
                records.add(type);
            }
        }
        return records;
    }
}
