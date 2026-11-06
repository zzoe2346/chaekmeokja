package com.chaekmeokja.acceptance.support;

import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * 예약 작업이 사용자를 작은 묶음으로 읽어도 끝까지 도는지 보는 테스트의 바탕(docs/work/2026-11-06-reminder-daily-review/spec.md
 * V42). 나머지는 {@link AcceptanceTest}와 같다.
 * <p>
 * 설정 둘을 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.reminder.batch-size}: 운영 500을 {@link #BATCH_SIZE}로. 사용자 5명으로 여러 묶음을 만들려는 것이다</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 작게. 설정이 달라 컨텍스트가 하나 더 뜨는데, 캐시된 컨텍스트마다 연결 풀을 잡고 있어
 * 테스트 DB의 연결 수가 모자라지 않게 한다({@link ActionLlmTest}와 같은 이유)</li>
 * </ul>
 * DB는 다른 테스트와 같이 쓰므로 한 번의 작업이 훑는 사용자는 그 테스트가 만든 사람보다 많다. 테스트는 자기가 만든 사용자만 확인한다.
 */
public abstract class ReminderSmallBatchTest extends AcceptanceTest {

	/** 테스트에서 쓰는 사용자 묶음 크기 */
	public static final int BATCH_SIZE = 2;

	@DynamicPropertySource
	static void smallBatch(DynamicPropertyRegistry registry) {
		registry.add("chaekmeokja.reminder.batch-size", () -> String.valueOf(BATCH_SIZE));
		registry.add("spring.datasource.hikari.maximum-pool-size", () -> "4");
	}

}
