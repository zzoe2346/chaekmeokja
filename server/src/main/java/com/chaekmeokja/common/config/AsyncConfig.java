package com.chaekmeokja.common.config;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableAsync;

/**
 * 비동기 실행을 켠다. 모듈 이벤트 리스너({@code @ApplicationModuleListener})가 커밋 뒤 Boot의 작업 실행기에서 따로 돈다. 받는 쪽이
 * 실패해도 보낸 쪽 응답은 그대로이고, 실패는 이벤트 기록({@code event_publication})에 남는다(ADR 0013).
 */
@Configuration(proxyBeanMethods = false)
@EnableAsync
class AsyncConfig {

}
