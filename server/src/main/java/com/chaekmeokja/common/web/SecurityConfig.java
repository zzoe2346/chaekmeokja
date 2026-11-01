package com.chaekmeokja.common.web;

import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;

/**
 * 0단계: 인증이 아직 없어 모든 요청을 허용한다. auth 기능 작업 때 JWT 인증으로 바꾸고 auth 모듈로 옮긴다.
 * <p>
 * 앱은 쿠키 세션 없이 Bearer 토큰으로 부르므로 CSRF와 세션을 끈다.
 */
@Configuration(proxyBeanMethods = false)
class SecurityConfig {

	@Bean
	SecurityFilterChain securityFilterChain(HttpSecurity http) throws Exception {
		return http
			.csrf(csrf -> csrf.disable())
			.sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
			.httpBasic(basic -> basic.disable())
			.formLogin(form -> form.disable())
			.authorizeHttpRequests(auth -> auth.anyRequest().permitAll())
			.build();
	}

}
