package com.chaekmeokja.acceptance.support;

import java.util.Map;

import org.springframework.test.context.ContextConfiguration;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * APNs 키 없이 띄운 서버의 테스트 바탕(docs/work/2026-11-06-reminder-daily-review/spec.md "APNs 연결", V38). 나머지는
 * {@link AcceptanceTest}와 같다. 가짜 APNs 주소({@link FakeApns})는 그대로 두어, 서버가 실제로 보내면 가짜에 기록이 남는다.
 * <p>
 * 설정을 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.push.apns.team-id}·{@code key-id}·{@code private-key}: 빈 값. 개발자 환경에 키가 없을 때(.env.example의 빈
 * {@code APNS_*})와 같은 장면이다</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 작게. 설정이 달라 컨텍스트가 하나 더 뜨므로 테스트 DB의 연결 수가 모자라지 않게
 * 한다({@link ActionLlmTest}와 같은 이유)</li>
 * </ul>
 */
@ContextConfiguration(initializers = ApnsKeylessTest.NoApnsKey.class)
public abstract class ApnsKeylessTest extends AcceptanceTest {

	@DynamicPropertySource
	static void smallPool(DynamicPropertyRegistry registry) {
		registry.add("spring.datasource.hikari.maximum-pool-size", () -> "4");
	}

	/** 위 목록의 APNs 값. {@link AcceptanceTest}의 가짜 APNs 값을 덮어야 해서 {@link OverridingProperties}로 넣는다 */
	static final class NoApnsKey extends OverridingProperties {

		@Override
		Map<String, Object> properties() {
			return Map.of("chaekmeokja.push.apns.team-id", "", "chaekmeokja.push.apns.key-id", "",
					"chaekmeokja.push.apns.private-key", "");
		}

	}

}
