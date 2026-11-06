package com.chaekmeokja.acceptance.support;

/**
 * APNs 키 없이 띄운 서버의 테스트 바탕(docs/work/2026-11-06-reminder-daily-review/spec.md "APNs 연결", V38). 설정은
 * {@link ReminderSharedSettings}에 있다(키 셋 빈 값). V39와 컨텍스트를 함께 써서 주소도 비어 있다. 서버가
 * 그래도 보내려 하면 빈 키로 서명하지 못해 행이 sent가 되지 않는다.
 */
public abstract class ApnsKeylessTest extends ReminderSharedSettings {

}
