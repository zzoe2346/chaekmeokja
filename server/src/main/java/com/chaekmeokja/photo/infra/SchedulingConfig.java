package com.chaekmeokja.photo.infra;

import org.springframework.context.annotation.Configuration;
import org.springframework.scheduling.annotation.EnableScheduling;

/** 예약 작업을 켠다(저장소 파일 지우기) */
@Configuration(proxyBeanMethods = false)
@EnableScheduling
class SchedulingConfig {

}
