package com.chaekmeokja.acceptance.support;

/**
 * 예약 작업이 사용자를 작은 묶음으로 읽어도 끝까지 도는지 보는 테스트의 바탕(docs/work/2026-11-06-reminder-daily-review/spec.md
 * V42). 설정은 {@link ReminderSharedSettings}에 있다(묶음 크기 {@link #BATCH_SIZE}, APNs 키 없음).
 */
public abstract class ReminderSmallBatchTest extends ReminderSharedSettings {

	/** 테스트에서 쓰는 사용자 묶음 크기 */
	public static final int BATCH_SIZE = 2;

}
