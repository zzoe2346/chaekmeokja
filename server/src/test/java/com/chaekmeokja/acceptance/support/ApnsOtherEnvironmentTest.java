package com.chaekmeokja.acceptance.support;

import java.util.Map;
import org.springframework.test.context.ContextConfiguration;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * {@code APNS_ENVIRONMENT}가 {@code production}이 아닌 값으로 띄운 서버의 테스트 바탕( "그 밖"). 나머지는 {@link AcceptanceTest}와 같다.
 * <p>
 * 설정을 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.push.apns.base-url}: 빈 값({@link ApnsProductionTest}와 같은 이유). 예약 작업을 돌리지 않는다</li>
 * <li>{@code APNS_ENVIRONMENT}: {@link #ENVIRONMENT}. "production이 아니면 sandbox"라서 {@code sandbox}도 {@code production}도 아닌
 * 값을 준다</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 1({@link TextCorrectorTest}와 같은 이유). 이 컨텍스트는 DB를 쓰지 않는다</li>
 * <li>{@code spring.main.lazy-initialization}: 켬. 이 컨텍스트는 설정 빈 하나만 읽으므로 JPA 같은 빈을 만들지 않아, 컨텍스트 캐시가 테스트 JVM 힙을
 * 넘지 않게 한다</li>
 * </ul>
 */
@ContextConfiguration(initializers = ApnsOtherEnvironmentTest.OtherApnsEnvironment.class)
public abstract class ApnsOtherEnvironmentTest extends AcceptanceTest {

    /** {@code production}이 아닌 환경 이름 */
    public static final String ENVIRONMENT = "staging";

    @DynamicPropertySource
    static void smallPool(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.hikari.maximum-pool-size", () -> "1");
    }

    /** 위 목록의 APNs 값. {@link AcceptanceTest}의 가짜 APNs 값을 덮어야 해서 {@link OverridingProperties}로 넣는다 */
    static final class OtherApnsEnvironment extends OverridingProperties {

        @Override
        Map<String, Object> properties() {
            return Map.of(
                    "chaekmeokja.push.apns.base-url",
                    "",
                    "APNS_ENVIRONMENT",
                    ENVIRONMENT,
                    "spring.main.lazy-initialization",
                    "true");
        }
    }
}
