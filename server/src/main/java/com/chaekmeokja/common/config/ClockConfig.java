package com.chaekmeokja.common.config;

import java.time.Clock;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/**
 * 현재 시각은 이 {@link Clock}에서 얻는다. 테스트는 이 빈을 바꿔 시간을 움직인다(자동 종료 같은 규칙).
 */
@Configuration(proxyBeanMethods = false)
class ClockConfig {

    @Bean
    Clock clock() {
        return Clock.systemUTC();
    }
}
