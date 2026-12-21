package com.chaekmeokja.common.web;

import org.springframework.context.annotation.Configuration;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.method.HandlerTypePredicate;
import org.springframework.web.servlet.config.annotation.PathMatchConfigurer;
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer;

/**
 * 우리 API 컨트롤러에만 {@code /v1}을 붙인다(경로에 버전을 두고, 호환되지 않는 변경만 {@code /v2}).
 * <p>
 * context-path로 붙이지 않은 이유: actuator(헬스 체크)까지 {@code /v1} 아래로 들어가 API 버전과 묶이기 때문이다.
 * 컨트롤러는 {@code @RequestMapping("/app-config")}처럼 버전 없이 쓴다.
 */
@Configuration(proxyBeanMethods = false)
class ApiPathConfig implements WebMvcConfigurer {

    static final String API_PREFIX = "/v1";

    @Override
    public void configurePathMatch(PathMatchConfigurer configurer) {
        configurer.addPathPrefix(
                API_PREFIX,
                HandlerTypePredicate.forAnnotation(RestController.class)
                        .and(HandlerTypePredicate.forBasePackage("com.chaekmeokja")));
    }
}
