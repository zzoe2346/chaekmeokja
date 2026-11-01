package com.chaekmeokja.acceptance.support;

import java.time.Duration;
import java.util.function.Consumer;
import java.util.function.Supplier;

/**
 * 서버가 뒤에서(스케줄러로) 하는 일을 HTTP로 확인한다. 자동 종료(SES-04)처럼 요청 없이 바뀌는 상태는 언제 바뀌는지
 * 정확히 알 수 없어서, 정해진 시간 동안 다시 불러 보며 확인한다.
 * <p>
 * 인수 테스트는 스케줄러 주기를 {@link #SCHEDULER_INTERVAL}로 줄여 띄운다({@link AcceptanceTest}). 시계({@link TestClock})를
 * 움직인 뒤 스케줄러가 몇 번 돌 시간만큼 기다리면 된다.
 */
public final class Eventually {

	/** 인수 테스트에서 서버 스케줄러가 도는 주기({@code chaekmeokja.sessions.auto-end-interval}) */
	static final Duration SCHEDULER_INTERVAL = Duration.ofMillis(200);

	/** 바뀌기를 기다리는 가장 긴 시간 */
	private static final Duration TIMEOUT = Duration.ofSeconds(10);

	/** 바뀌지 않는 것을 확인할 때 지켜보는 시간. 스케줄러가 열 번 돌 시간이다 */
	private static final Duration HOLD = SCHEDULER_INTERVAL.multipliedBy(10);

	private Eventually() {
	}

	/** {@code fetch}로 부른 결과가 {@code assertion}을 통과할 때까지 다시 부른다. 10초 안에 통과하지 못하면 마지막 실패를 던진다 */
	public static <T> T expect(Supplier<T> fetch, Consumer<T> assertion) {
		long deadline = System.nanoTime() + TIMEOUT.toNanos();
		while (true) {
			T value = fetch.get();
			try {
				assertion.accept(value);
				return value;
			}
			catch (AssertionError e) {
				if (System.nanoTime() > deadline) {
					throw e;
				}
			}
			pause();
		}
	}

	/** 스케줄러가 열 번 돌 시간 동안 {@code fetch}로 부른 결과가 계속 {@code assertion}을 통과하는지 본다 */
	public static <T> T expectStill(Supplier<T> fetch, Consumer<T> assertion) {
		long until = System.nanoTime() + HOLD.toNanos();
		T value;
		do {
			value = fetch.get();
			assertion.accept(value);
			pause();
		}
		while (System.nanoTime() < until);
		return value;
	}

	private static void pause() {
		try {
			Thread.sleep(SCHEDULER_INTERVAL.toMillis() / 2);
		}
		catch (InterruptedException e) {
			Thread.currentThread().interrupt();
			throw new IllegalStateException("기다리다 끊겼다", e);
		}
	}

}
