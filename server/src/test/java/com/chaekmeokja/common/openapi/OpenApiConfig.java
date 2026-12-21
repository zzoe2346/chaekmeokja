package com.chaekmeokja.common.openapi;

import io.swagger.v3.core.jackson.ModelResolver;
import io.swagger.v3.core.jackson.TypeNameResolver;
import io.swagger.v3.oas.models.OpenAPI;
import io.swagger.v3.oas.models.PathItem;
import io.swagger.v3.oas.models.Paths;
import io.swagger.v3.oas.models.info.Info;
import io.swagger.v3.oas.models.servers.Server;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import org.springdoc.core.customizers.OpenApiCustomizer;
import org.springdoc.core.customizers.OperationCustomizer;
import org.springdoc.core.providers.ObjectMapperProvider;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.util.StringUtils;

/**
 * OpenAPI 문서(server/openapi.yaml)를 만드는 설정. 테스트 classpath에만 있고, 문서 테스트가 api-docs를 켤 때만 쓴다.
 * <p>
 * 만들기 설정(3.1, 이름순, JSON, 넣지 않는 경로)은 {@code application.yml}의 {@code springdoc}에 있다.
 */
@Configuration(proxyBeanMethods = false)
@ConditionalOnProperty(name = "springdoc.api-docs.enabled", havingValue = "true")
class OpenApiConfig {

    static final String SERVER_URL = "https://chaekmeokja-api.jeongseonghun.com/v1";

    static final String API_PREFIX = "/v1";

    @Bean
    OpenAPI chaekmeokjaOpenApi() {
        return new OpenAPI()
                .info(new Info().title("책먹자 API").version("v1"))
                .servers(List.of(new Server().url(SERVER_URL)));
    }

    /** 경로에서 {@code /v1}을 뗀다. {@code servers}가 {@code /v1}을 갖는다 */
    @Bean
    OpenApiCustomizer stripApiPrefix() {
        return openApi -> {
            Map<String, PathItem> stripped = new TreeMap<>();
            openApi.getPaths().forEach((path, item) -> {
                if (path.startsWith(API_PREFIX + "/")) {
                    stripped.put(path.substring(API_PREFIX.length()), item);
                }
            });
            Paths paths = new Paths();
            stripped.forEach(paths::addPathItem);
            openApi.setPaths(paths);
        };
    }

    /**
     * operationId를 "컨트롤러 이름 + 메서드 이름"으로 둔다({@code HighlightController.list} → {@code highlightList}).
     * 기본값은 메서드 이름에 {@code _1}, {@code _2}가 붙고, 컨트롤러를 더하면 번호가 밀려 iOS 생성 코드의 이름이 바뀐다.
     */
    @Bean
    OperationCustomizer stableOperationId() {
        return (operation, handler) -> {
            String controller = handler.getBeanType().getSimpleName().replaceFirst("Controller$", "");
            operation.setOperationId(StringUtils.uncapitalize(controller)
                    + StringUtils.capitalize(handler.getMethod().getName()));
            return operation;
        };
    }

    /**
     * 안쪽 record의 스키마 이름에 바깥 타입 이름을 붙인다({@code MeResponse.Agreements} → {@code MeResponseAgreements}).
     * 기본값은 짧은 이름이라 {@code MeResponse.Agreements}와 {@code AppConfigResponse.Agreements}가 한 스키마로 합쳐진다.
     */
    @Bean
    ModelResolver nestedTypeNames(ObjectMapperProvider mappers) {
        return new ModelResolver(mappers.jsonMapper(), new NestedTypeNameResolver()).openapi31(mappers.isOpenapi31());
    }

    static final class NestedTypeNameResolver extends TypeNameResolver {

        @Override
        protected String getNameOfClass(Class<?> type) {
            String name = super.getNameOfClass(type);
            Class<?> outer = type.getEnclosingClass();
            return outer == null ? name : getNameOfClass(outer) + name;
        }
    }
}
