package com.chaekmeokja.common.web;

import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * 로그인 없이 부르는 API에 붙인다(로그인, 토큰 갱신, 앱 설정). 붙이지 않은 API는 모두 액세스 토큰이 필요하다.
 * <p>
 * 열어 둘 곳을 표시하는 방식이라, 새 API를 만들고 잊어도 닫혀 있다. 검사는 auth 모듈의 보안 설정이 한다.
 */
@Target({ ElementType.METHOD, ElementType.TYPE })
@Retention(RetentionPolicy.RUNTIME)
@Documented
public @interface PublicApi {
}
