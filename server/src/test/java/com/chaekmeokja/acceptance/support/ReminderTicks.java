package com.chaekmeokja.acceptance.support;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import org.springframework.context.ApplicationContext;

/**
 * 오늘의 복습 예약 작업을 테스트가 직접 한 번 돌린다( 머리말).
 * 예약은 {@link AcceptanceTest}가 {@code chaekmeokja.reminder.tick-enabled=false}로 끈다. 1분마다 저절로 돌면 시계를 움직이는 시나리오가
 * 흔들리기 때문이다.
 * <p>
 * 서버의 {@code ReminderTicker}는 이름 문자열로만 찾는다. 테스트가 구현 형 없이 컴파일돼야 하기 때문이다(테스트
 * 커밋이 구현보다 먼저 들어간다). 클래스나 빈이 없으면 예외로 실패한다.
 */
public final class ReminderTicks {

    /** 예약 작업 {@code ReminderTicker.tick()} */
    public static final String TICKER = "com.chaekmeokja.reminder.application.ReminderTicker";

    private final ApplicationContext context;

    public ReminderTicks(ApplicationContext context) {
        this.context = context;
    }

    /** 서버의 {@code ReminderTicker} 빈에서 {@code tick()}을 한 번 부른다. 작업이 던진 예외는 그대로 던진다 */
    public void tick() {
        Class<?> type;
        try {
            type = Class.forName(TICKER, true, context.getClassLoader());
        } catch (ClassNotFoundException e) {
            throw new IllegalStateException("서버에 " + TICKER + "가 없다", e);
        }
        Object bean = context.getBean(type);
        Method tick = tickMethod(type);
        try {
            tick.invoke(bean);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause();
            if (cause instanceof RuntimeException runtime) {
                throw runtime;
            }
            if (cause instanceof Error error) {
                throw error;
            }
            throw new IllegalStateException("tick()이 실패했다", cause);
        } catch (IllegalAccessException e) {
            throw new IllegalStateException("tick()을 부를 수 없다", e);
        }
    }

    private static Method tickMethod(Class<?> type) {
        try {
            return type.getMethod("tick");
        } catch (NoSuchMethodException e) {
            try {
                Method declared = type.getDeclaredMethod("tick");
                declared.setAccessible(true);
                return declared;
            } catch (NoSuchMethodException missing) {
                throw new IllegalStateException(TICKER + "에 tick()이 없다", missing);
            }
        }
    }
}
