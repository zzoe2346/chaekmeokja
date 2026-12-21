package com.chaekmeokja.acceptance.support;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import org.springframework.context.ApplicationContext;

/**
 * 계정 완전 삭제 작업을 테스트가 직접 한 번 돌린다( 머리말).
 * 예약은 {@link AcceptanceTest}가 {@code chaekmeokja.account-purge.enabled=false}로 끈다. 저절로 돌면 있던 테스트가 지운 계정의 행이
 * 사라지고, 시계를 움직이는 시나리오가 흔들리기 때문이다.
 * <p>
 * 서버의 {@code AccountPurger}는 {@link ReminderTicks}처럼 이름 문자열로만 찾는다. 테스트가 구현 형 없이 컴파일돼야 하기 때문이다
 * (테스트 커밋이 구현보다 먼저 들어간다). 클래스나 빈이 없으면 예외로 실패한다.
 */
public final class AccountPurges {

    /** {@code AccountPurger.purge()} */
    public static final String PURGER = "com.chaekmeokja.user.application.AccountPurger";

    private final ApplicationContext context;

    public AccountPurges(ApplicationContext context) {
        this.context = context;
    }

    /** 서버의 {@code AccountPurger} 빈에서 {@code purge()}를 한 번 부른다. 작업이 던진 예외는 그대로 던진다 */
    public void purge() {
        Class<?> type;
        try {
            type = Class.forName(PURGER, true, context.getClassLoader());
        } catch (ClassNotFoundException e) {
            throw new IllegalStateException("서버에 " + PURGER + "가 없다", e);
        }
        Object bean = context.getBean(type);
        Method purge = purgeMethod(type);
        try {
            purge.invoke(bean);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause();
            if (cause instanceof RuntimeException runtime) {
                throw runtime;
            }
            if (cause instanceof Error error) {
                throw error;
            }
            throw new IllegalStateException("purge()가 실패했다", cause);
        } catch (IllegalAccessException e) {
            throw new IllegalStateException("purge()를 부를 수 없다", e);
        }
    }

    private static Method purgeMethod(Class<?> type) {
        try {
            return type.getMethod("purge");
        } catch (NoSuchMethodException e) {
            try {
                Method declared = type.getDeclaredMethod("purge");
                declared.setAccessible(true);
                return declared;
            } catch (NoSuchMethodException missing) {
                throw new IllegalStateException(PURGER + "에 purge()가 없다", missing);
            }
        }
    }
}
