package com.chaekmeokja.acceptance.support;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import org.springframework.context.ApplicationContext;

/**
 * 서버가 고른 APNs 주소를 읽는다. 실제 애플 주소로는 보낼 수 없으므로
 * 요청이 아니라 서버 설정 빈의 값으로 본다.
 * <p>
 * 서버의 {@code ApnsProperties}는 이름 문자열로만 찾는다({@link ReminderTicks}와 같은 이유: 테스트가 구현 형 없이 컴파일돼야 한다). 클래스나 빈,
 * {@code baseUrl()}이 없으면 예외로 실패한다.
 */
public final class ApnsSettings {

    /** APNs 연결의 설정 빈 */
    public static final String PROPERTIES = "com.chaekmeokja.reminder.infra.apns.ApnsProperties";

    private final ApplicationContext context;

    public ApnsSettings(ApplicationContext context) {
        this.context = context;
    }

    /** 서버의 {@code ApnsProperties} 빈의 {@code baseUrl()}: 서버가 푸시를 보낼 주소 */
    public String baseUrl() {
        Class<?> type;
        try {
            type = Class.forName(PROPERTIES, true, context.getClassLoader());
        } catch (ClassNotFoundException e) {
            throw new IllegalStateException("서버에 " + PROPERTIES + "가 없다", e);
        }
        Object bean = context.getBean(type);
        try {
            Method baseUrl = type.getMethod("baseUrl");
            Object value = baseUrl.invoke(bean);
            return value == null ? null : value.toString();
        } catch (NoSuchMethodException e) {
            throw new IllegalStateException(PROPERTIES + "에 baseUrl()이 없다", e);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause();
            if (cause instanceof RuntimeException runtime) {
                throw runtime;
            }
            throw new IllegalStateException("baseUrl()이 실패했다", cause);
        } catch (IllegalAccessException e) {
            throw new IllegalStateException("baseUrl()을 부를 수 없다", e);
        }
    }
}
