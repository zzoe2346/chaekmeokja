package com.chaekmeokja.common.openapi;

import io.swagger.v3.oas.models.media.ArraySchema;
import io.swagger.v3.oas.models.media.IntegerSchema;
import io.swagger.v3.oas.models.media.NumberSchema;
import io.swagger.v3.oas.models.media.ObjectSchema;
import io.swagger.v3.oas.models.media.Schema;
import io.swagger.v3.oas.models.media.StringSchema;
import java.util.List;
import java.util.Map;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * 사진 등록 요청의 {@code clientOcr}를 version 1 모양 스키마로 보인다(CAP-08 V8).
 * <p>
 * 서버는 {@code clientOcr}를 {@code JsonNode}로 받아 모양을 직접 검사한다(역직렬화 실패로 400이 나지 않고, 받은 객체를 그대로
 * 저장하게). 그래서 springdoc은 빈 객체 스키마를 만든다. iOS 생성 클라이언트가 타입으로 쓰게 문서에서만 바꾼다(ADR 0030). 범위·상한
 * 규칙은 문서에 적지 않는다(상한은 {@code GET /app-config}). {@link OpenApiConfig}처럼 문서 테스트가 api-docs를 켤 때만 쓴다.
 */
@Configuration(proxyBeanMethods = false)
// swagger 모델이 제네릭 없는 Schema·Map<String, Schema>를 돌려줘 피할 수 없다
@SuppressWarnings({"rawtypes", "unchecked"})
@ConditionalOnProperty(name = "springdoc.api-docs.enabled", havingValue = "true")
class OpenApiClientOcrConfig {

    static final String REQUEST = "RegisterPhoto";

    static final String CLIENT_OCR = "ClientOcr";

    static final String LINE = "ClientOcrLine";

    static final String WORD = "ClientOcrWord";

    static final String BOX = "ClientOcrBox";

    private static final String REF_PREFIX = "#/components/schemas/";

    @Bean
    OpenApiCustomizer clientOcrSchema() {
        return openApi -> {
            Map<String, Schema> schemas = openApi.getComponents().getSchemas();
            Schema<?> request = schemas.get(REQUEST);
            if (request == null
                    || request.getProperties() == null
                    || !request.getProperties().containsKey("clientOcr")) {
                return;
            }
            schemas.put(
                    BOX,
                    object(Map.of("x", unit(), "y", unit(), "w", unit(), "h", unit()), List.of("h", "w", "x", "y")));
            schemas.put(WORD, object(Map.of("text", new StringSchema(), "box", ref(BOX)), List.of("box", "text")));
            schemas.put(
                    LINE,
                    object(
                            Map.of(
                                    "text",
                                    new StringSchema(),
                                    "confidence",
                                    unit(),
                                    "box",
                                    ref(BOX),
                                    "words",
                                    new ArraySchema().items(ref(WORD))),
                            List.of("box", "confidence", "text", "words")));
            schemas.put(
                    CLIENT_OCR,
                    object(
                            Map.of(
                                    "version",
                                    new IntegerSchema(),
                                    "engine",
                                    new StringSchema(),
                                    "imageWidth",
                                    new IntegerSchema(),
                                    "imageHeight",
                                    new IntegerSchema(),
                                    "lines",
                                    new ArraySchema().items(ref(LINE))),
                            List.of("engine", "imageHeight", "imageWidth", "lines", "version")));
            request.getProperties().put("clientOcr", ref(CLIENT_OCR));
        };
    }

    private static Schema<?> object(Map<String, Schema> properties, List<String> required) {
        ObjectSchema schema = new ObjectSchema();
        properties.entrySet().stream()
                .sorted(Map.Entry.comparingByKey())
                .forEach(e -> schema.addProperty(e.getKey(), e.getValue()));
        schema.setRequired(required);
        return schema;
    }

    private static Schema<?> unit() {
        return new NumberSchema().format("double");
    }

    private static Schema<?> ref(String name) {
        return new Schema<>().$ref(REF_PREFIX + name);
    }
}
