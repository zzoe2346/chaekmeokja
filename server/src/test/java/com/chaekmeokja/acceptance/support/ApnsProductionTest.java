package com.chaekmeokja.acceptance.support;

/**
 * {@code APNS_ENVIRONMENT=production}으로 띄운 서버의 테스트 바탕(docs/work/2026-11-06-reminder-daily-review/spec.md "APNs 연결", V39).
 * 설정은 {@link ReminderSharedSettings}에 있다(주소 빈 값, {@code APNS_ENVIRONMENT} 이름 그대로). 키가 비어 있어 이 컨텍스트에서 예약 작업이
 * 돌아도 실제 애플 주소로 나가지 않는다.
 */
public abstract class ApnsProductionTest extends ReminderSharedSettings {

}
