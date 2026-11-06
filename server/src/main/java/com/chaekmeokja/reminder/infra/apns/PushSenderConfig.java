package com.chaekmeokja.reminder.infra.apns;

import java.time.Clock;

import com.chaekmeokja.reminder.application.PushSender;
import tools.jackson.databind.json.JsonMapper;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;

/** 키가 있으면 {@link ApnsPushSender}, 셋 중 하나라도 비면 {@link LoggingPushSender}(spec "APNs 연결") */
@Configuration(proxyBeanMethods = false)
class PushSenderConfig {

	private static final Logger log = LoggerFactory.getLogger(PushSenderConfig.class);

	@Bean
	PushSender pushSender(ApnsProperties apns, JsonMapper json, Clock clock) {
		if (!apns.hasKeys()) {
			log.warn("APNs 키 없음, 푸시를 보내지 않음");
			return new LoggingPushSender();
		}
		return new ApnsPushSender(apns, json, clock);
	}

}
