package com.chaekmeokja.common.openapi;

import com.chaekmeokja.common.web.PublicApi;
import io.swagger.v3.oas.models.Components;
import io.swagger.v3.oas.models.media.Content;
import io.swagger.v3.oas.models.media.JsonSchema;
import io.swagger.v3.oas.models.media.MediaType;
import io.swagger.v3.oas.models.media.Schema;
import io.swagger.v3.oas.models.responses.ApiResponse;
import io.swagger.v3.oas.models.security.SecurityRequirement;
import io.swagger.v3.oas.models.security.SecurityScheme;
import java.util.LinkedHashSet;
import java.util.List;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springdoc.core.customizers.OperationCustomizer;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * OpenAPI 문서의 인증 방식과 공통 에러 응답.
 * {@link OpenApiConfig}처럼 문서 테스트가 api-docs를 켤 때만 쓴다.
 */
@Configuration(proxyBeanMethods = false)
// swagger 모델이 제네릭 없는 Schema·Map<String, Schema>를 돌려줘 피할 수 없다
@SuppressWarnings({"rawtypes", "unchecked"})
@ConditionalOnProperty(name = "springdoc.api-docs.enabled", havingValue = "true")
class OpenApiSecurityConfig {

    static final String BEARER_AUTH = "bearerAuth";

    static final String ERROR_RESPONSE = "ErrorResponse";

    /** {@code components.securitySchemes.bearerAuth}: 액세스 토큰(JWT)을 {@code Authorization: Bearer}로 */
    @Bean
    OpenApiCustomizer bearerAuthScheme() {
        return openApi -> {
            if (openApi.getComponents() == null) {
                openApi.setComponents(new Components());
            }
            openApi.getComponents()
                    .addSecuritySchemes(
                            BEARER_AUTH,
                            new SecurityScheme()
                                    .type(SecurityScheme.Type.HTTP)
                                    .scheme("bearer")
                                    .bearerFormat("JWT"));
        };
    }

    /**
     * 인증: {@link PublicApi}를 붙인 메서드(또는 클래스)는 {@code security: []}, 나머지는 {@code bearerAuth}.
     * 서버의 공개 여부도 같은 주석으로 정한다({@code auth.infra.security.SecurityConfig}).
     */
    @Bean
    OperationCustomizer securityByPublicApi() {
        return (operation, handler) -> {
            boolean open = handler.hasMethodAnnotation(PublicApi.class)
                    || handler.getBeanType().isAnnotationPresent(PublicApi.class);
            operation.setSecurity(open ? List.of() : List.of(new SecurityRequirement().addList(BEARER_AUTH)));
            return operation;
        };
    }

    /**
     * 공통 에러 {@code { code, message, details }}를 스키마 하나로 두고, 모든 엔드포인트의
     * {@code default} 응답이 가리키게 한다. 엔드포인트마다 나올 수 있는 에러 코드 목록은 넣지 않는다.
     */
    @Bean
    OpenApiCustomizer commonErrorResponse() {
        return openApi -> {
            Schema<?> error = new JsonSchema()
                    .types(types("object"))
                    .addProperty("code", new JsonSchema().types(types("string")))
                    .addProperty("message", new JsonSchema().types(types("string")))
                    .addProperty("details", new JsonSchema().types(types("object", "null")))
                    .required(List.of("code", "message"));
            openApi.getComponents().addSchemas(ERROR_RESPONSE, error);
            ApiResponse defaultResponse = new ApiResponse()
                    .description("에러. 분기는 code로, message는 화면에 그대로 띄운다")
                    .content(new Content()
                            .addMediaType(
                                    org.springframework.http.MediaType.APPLICATION_JSON_VALUE,
                                    new MediaType()
                                            .schema(new JsonSchema().$ref("#/components/schemas/" + ERROR_RESPONSE))));
            openApi.getPaths()
                    .values()
                    .forEach(item -> item.readOperations()
                            .forEach(op -> op.getResponses().addApiResponse("default", defaultResponse)));
        };
    }

    private static LinkedHashSet<String> types(String... names) {
        return new LinkedHashSet<>(List.of(names));
    }
}
