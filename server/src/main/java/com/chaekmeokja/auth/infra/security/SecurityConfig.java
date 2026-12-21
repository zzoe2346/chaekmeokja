package com.chaekmeokja.auth.infra.security;

import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.error.ErrorResponse;
import com.chaekmeokja.common.web.PublicApi;
import jakarta.servlet.DispatcherType;
import jakarta.servlet.http.HttpServletRequest;
import java.util.List;
import java.util.function.Supplier;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.MediaType;
import org.springframework.security.authentication.AnonymousAuthenticationToken;
import org.springframework.security.authorization.AuthorizationDecision;
import org.springframework.security.authorization.AuthorizationManager;
import org.springframework.security.authorization.AuthorizationResult;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.core.Authentication;
import org.springframework.security.oauth2.server.resource.web.BearerTokenResolver;
import org.springframework.security.oauth2.server.resource.web.DefaultBearerTokenResolver;
import org.springframework.security.web.AuthenticationEntryPoint;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.access.intercept.RequestAuthorizationContext;
import org.springframework.web.HttpMediaTypeException;
import org.springframework.web.HttpRequestMethodNotSupportedException;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerExecutionChain;
import org.springframework.web.servlet.HandlerMapping;
import tools.jackson.databind.json.JsonMapper;

/**
 * 인증 규칙. 앱은 쿠키 세션 없이 {@code Authorization: Bearer <액세스 토큰>}으로 부르므로 CSRF와 세션을 끈다.
 * <p>
 * 기본은 닫힘: 우리 컨트롤러의 API는 {@link PublicApi}를 붙인 것 말고 모두 로그인이 필요하다. 새 API를 만들고 잊어도 열리지 않는다.
 * 컨트롤러가 아닌 핸들러(RouterFunction 같은 다른 HandlerMapping)는 {@link PublicApi}를 붙일 수 없으니 언제나 로그인이 필요하다.
 * 어느 핸들러에도 맞지 않는 경로는 토큰이 없거나 정상이면 404로 보낸다(없는 것을 401로 숨기지 않는다, 인수 테스트 지원 검사).
 * 틀린 토큰을 달았으면 토큰 검사가 먼저라 401이다.
 * 그래서 모든 경로({@code /**})를 받는 정적 리소스 매핑은 끈다({@code spring.web.resources.add-mappings: false}).
 * CORS preflight는 MVC가 컨트롤러 메서드가 아닌 핸들러로 바꿔 주므로 로그인이 필요하다. 앱은 preflight를 보내지 않는다(CORS를 켤 때 다시 본다).
 * 토큰 없음·틀림·만료는 모두 {@code 401 UNAUTHORIZED} 공통 에러 형식이다.
 * <p>
 * 공개 API는 Authorization 헤더를 아예 읽지 않는다. 앱이 만료된 액세스 토큰을 단 채 {@code /auth/refresh}를 불러도
 * UNAUTHORIZED가 아니라 갱신 결과를 받아야 하기 때문이다(UNAUTHORIZED면 앱은 다시 갱신하러 가서 끝나지 않는다).
 * <p>
 * actuator는 컨트롤러가 아니라 이 검사 밖이라 경로로 정한다: 헬스 체크와 지표만 열고 나머지는 닫는다.
 * 지표({@code /actuator/prometheus})는 운영 프로필에서만 내보내고, 그때는 관리 포트(8081)에만 있다(application-ops.yml).
 * Tunnel은 8080만 가리키므로 밖에서 닿지 않는다. 기본 프로필에서는 내보내지 않아 404다.
 * 운영 프로필의 8080 헬스 체크는 {@code /healthz}다(관리 포트를 나눠 8080에 actuator가 없다).
 */
@Configuration(proxyBeanMethods = false)
class SecurityConfig {

    @Bean
    SecurityFilterChain securityFilterChain(
            HttpSecurity http, ObjectProvider<HandlerMapping> handlerMappings, JsonMapper json) throws Exception {
        // DispatcherServlet과 같은 순서로 본다. 빈은 요청 때 꺼낸다(필터 체인이 MVC 빈보다 먼저 만들어질 수 있다)
        Supplier<List<HandlerMapping>> handlers =
                () -> handlerMappings.orderedStream().toList();
        AuthenticationEntryPoint unauthorized = (request, response, e) -> {
            response.setStatus(ErrorCode.UNAUTHORIZED.status().value());
            response.setContentType(MediaType.APPLICATION_JSON_VALUE);
            response.setCharacterEncoding("UTF-8");
            response.setHeader("WWW-Authenticate", "Bearer");
            json.writeValue(response.getOutputStream(), ErrorResponse.of(ErrorCode.UNAUTHORIZED));
        };
        return http.csrf(csrf -> csrf.disable())
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .httpBasic(basic -> basic.disable())
                .formLogin(form -> form.disable())
                .authorizeHttpRequests(auth -> auth
                        // 에러 응답(ApiErrorController)과 헬스 체크는 열어 둔다. 지표는 운영 프로필의 관리 포트에만 있다(위 설명)
                        .dispatcherTypeMatchers(DispatcherType.ERROR)
                        .permitAll()
                        .requestMatchers("/error", "/actuator/health", "/actuator/prometheus", "/healthz")
                        .permitAll()
                        .requestMatchers("/actuator/**")
                        .denyAll()
                        .anyRequest()
                        .access(loginUnlessPublic(handlers)))
                .oauth2ResourceServer(resource -> resource.jwt(jwt -> {})
                        .bearerTokenResolver(ignoredOnPublicApi(handlers))
                        .authenticationEntryPoint(unauthorized))
                .exceptionHandling(e -> e.authenticationEntryPoint(unauthorized))
                .build();
    }

    /** 요청이 갈 핸들러를 찾아, {@link PublicApi}를 붙인 컨트롤러 메서드면 허용하고 아니면 로그인을 요구한다. 맞는 핸들러가 없으면 허용(404·400은 MVC가 낸다) */
    private static AuthorizationManager<RequestAuthorizationContext> loginUnlessPublic(
            Supplier<List<HandlerMapping>> handlers) {
        return new AuthorizationManager<>() {
            @Override
            public AuthorizationResult authorize(
                    Supplier<? extends Authentication> authentication, RequestAuthorizationContext context) {
                Object handler = handlerOf(handlers.get(), context.getRequest());
                if (handler == null || isPublic(handler)) {
                    return new AuthorizationDecision(true);
                }
                Authentication auth = authentication.get();
                return new AuthorizationDecision(
                        auth != null && auth.isAuthenticated() && !(auth instanceof AnonymousAuthenticationToken));
            }
        };
    }

    /** 공개 API면 헤더에 토큰이 있어도 없는 것으로 본다 */
    private static BearerTokenResolver ignoredOnPublicApi(Supplier<List<HandlerMapping>> handlers) {
        DefaultBearerTokenResolver header = new DefaultBearerTokenResolver();
        return request -> {
            Object handler = handlerOf(handlers.get(), request);
            return handler != null && isPublic(handler) ? null : header.resolve(request);
        };
    }

    /** DispatcherServlet처럼 첫 번째로 맞는 핸들러. 컨트롤러 메서드가 아닐 수도 있다 */
    private static Object handlerOf(List<HandlerMapping> handlers, HttpServletRequest request) {
        try {
            for (HandlerMapping mapping : handlers) {
                HandlerExecutionChain chain = mapping.getHandler(request);
                if (chain != null) {
                    return chain.getHandler();
                }
            }
            return null;
        } catch (HttpRequestMethodNotSupportedException | HttpMediaTypeException methodNotAllowedOrMediaType) {
            // 경로는 맞는데 메서드·Content-Type이 틀린 경우. MVC가 400 BAD_REQUEST를 낸다
            return null;
        } catch (Exception e) {
            // 그 밖의 실패는 허용으로 바꾸지 않는다(500)
            throw new IllegalStateException("요청을 처리할 핸들러를 찾지 못했다", e);
        }
    }

    private static boolean isPublic(Object handler) {
        return handler instanceof HandlerMethod method
                && (method.hasMethodAnnotation(PublicApi.class)
                        || method.getBeanType().isAnnotationPresent(PublicApi.class));
    }
}
