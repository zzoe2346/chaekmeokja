package com.chaekmeokja.acceptance.support;

import java.util.Map;
import org.springframework.test.context.ContextConfiguration;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * 오늘의 복습 테스트 바탕 셋({@link ReminderSmallBatchTest}, {@link ApnsKeylessTest}, {@link ApnsProductionTest})과 책 찾기 키 없음
 * 바탕({@link BookSearchKeylessTest})이 함께 쓰는 설정. 나머지는 {@link AcceptanceTest}와 같다.
 * <p>
 * 셋은 이 클래스의 설정만 물려받고 따로 더하지 않는다. 그래서 스프링 컨텍스트가 하나만 뜬다. 설정이 다른 컨텍스트마다 캐시에 남아 테스트 JVM 힙을
 * 넘었기 때문이다(전체 실행에서 {@code OutOfMemoryError}). 바탕을 고칠 때 하위 클래스에 설정을 더하면 컨텍스트가 다시 갈라진다.
 * <p>
 * 설정을 바꾼다:
 * <ul>
 * <li>{@code chaekmeokja.push.apns.team-id}·{@code key-id}·{@code private-key}: 빈 값. 개발자 환경에 키가 없을 때(.env.example의 빈
 * {@code APNS_*})와 같은 장면이다(V38). 서버는 보내는 셈만 치므로 이 컨텍스트의 예약 작업은 밖으로 나가지 않는다. 서버가 그래도 보내려 하면 빈 키로
 * 서명하지 못해 행이 sent가 되지 않는다</li>
 * <li>{@code chaekmeokja.push.apns.base-url}: 빈 값, {@code APNS_ENVIRONMENT}: {@code production}. 운영처럼 주소를 따로 주지 않아 서버가 환경
 * 변수 이름으로 고르게 한다(V39)</li>
 * <li>{@code chaekmeokja.book-search.api-key}: 빈 값. 카카오 키가 없을 때(.env.example의 빈 {@code KAKAO_REST_API_KEY})와 같은
 * 장면이다. 키 없는 바탕이라 APNs와 한 컨텍스트에 둔다. 이 컨텍스트의 다른 테스트는 책 찾기를 쓰지 않는다</li>
 * <li>{@code chaekmeokja.reminder.batch-size}: 운영 500을 {@link ReminderSmallBatchTest#BATCH_SIZE}로. 사용자 5명으로 여러 묶음을 만든다(V42)</li>
 * <li>{@code spring.datasource.hikari.maximum-pool-size}: 2. 캐시된 컨텍스트마다 연결 풀을 잡고 있어 테스트 DB의 연결 상한(100)을 넘지 않게
 * 한다({@link TextCorrectorTest}와 같은 이유). 이 바탕의 테스트는 동시 요청을 보내지 않아 둘이면 된다</li>
 * </ul>
 * DB는 다른 테스트와 같이 쓰므로 한 번의 작업이 훑는 사용자는 그 테스트가 만든 사람보다 많다. 테스트는 자기가 만든 사용자만 확인한다.
 */
@ContextConfiguration(initializers = ReminderSharedSettings.ReminderApns.class)
abstract class ReminderSharedSettings extends AcceptanceTest {

    @DynamicPropertySource
    static void reminderSettings(DynamicPropertyRegistry registry) {
        registry.add("chaekmeokja.reminder.batch-size", () -> String.valueOf(ReminderSmallBatchTest.BATCH_SIZE));
        registry.add("spring.datasource.hikari.maximum-pool-size", () -> "2");
    }

    /** 위 목록의 APNs 값. {@link AcceptanceTest}의 가짜 APNs 값을 덮어야 해서 {@link OverridingProperties}로 넣는다 */
    static final class ReminderApns extends OverridingProperties {

        @Override
        Map<String, Object> properties() {
            return Map.of(
                    "chaekmeokja.push.apns.team-id",
                    "",
                    "chaekmeokja.push.apns.key-id",
                    "",
                    "chaekmeokja.push.apns.private-key",
                    "",
                    "chaekmeokja.push.apns.base-url",
                    "",
                    "APNS_ENVIRONMENT",
                    "production",
                    "chaekmeokja.book-search.api-key",
                    "");
        }
    }
}
