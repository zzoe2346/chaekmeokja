package com.chaekmeokja.acceptance.support;

import java.util.Map;
import org.springframework.context.ApplicationContextInitializer;
import org.springframework.context.ConfigurableApplicationContext;
import org.springframework.core.env.MapPropertySource;

/**
 * {@link AcceptanceTest}가 {@code @DynamicPropertySource}로 넣은 값을 바꾸는 바탕 클래스가 쓰는 초기화기. 바탕 클래스에
 * {@code @ContextConfiguration(initializers = …)}로 붙인다.
 * <p>
 * 하위 클래스의 {@code @DynamicPropertySource}로는 덮지 못한다. Spring이 하위 클래스의 메서드를 먼저 부르고 상위({@link AcceptanceTest})를 뒤에
 * 불러 같은 키는 상위 값이 남는다(spring-test 7 {@code DynamicPropertiesContextCustomizerFactory}). 이 초기화기는 그 뒤에 돌아 맨 앞에 속성
 * 묶음을 더하므로 이 값이 이긴다. 바탕 클래스의 테스트는 바뀐 값을 {@code Environment}로 먼저 확인한다.
 */
abstract class OverridingProperties implements ApplicationContextInitializer<ConfigurableApplicationContext> {

    /** 덮을 키와 값 */
    abstract Map<String, Object> properties();

    @Override
    public final void initialize(ConfigurableApplicationContext context) {
        context.getEnvironment()
                .getPropertySources()
                .addFirst(new MapPropertySource(getClass().getName(), properties()));
    }
}
