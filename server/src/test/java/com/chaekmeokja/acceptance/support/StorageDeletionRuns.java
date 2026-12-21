package com.chaekmeokja.acceptance.support;

import java.lang.reflect.InvocationTargetException;
import java.lang.reflect.Method;
import org.springframework.context.ApplicationContext;

/**
 * 저장소 파일 지우기 작업({@code StorageDeletionJob})을 테스트가 직접
 * 한 번 돌린다. 짧은 주기로 바꾸면 설정이 다른 스프링 컨텍스트가 하나 더 뜨고, 그 작업이 다른 테스트 동안 살아 있으면
 * {@code storage_deletions}를 보는 테스트의 줄을 먼저 지운다(Lib05StorageDeletionJobTest 주석). 그래서 있는 컨텍스트에서 작업 한 번만 부른다.
 * <p>
 * {@link ReminderTicks}처럼 이름 문자열로만 찾는다. 클래스나 빈이 없으면 예외로 실패한다.
 */
public final class StorageDeletionRuns {

    /** 사진 모듈의 파일 지우기 예약 작업 */
    public static final String JOB = "com.chaekmeokja.photo.application.StorageDeletionJob";

    private final ApplicationContext context;

    public StorageDeletionRuns(ApplicationContext context) {
        this.context = context;
    }

    /** 서버의 {@code StorageDeletionJob} 빈에서 {@code run()}을 한 번 부른다. 작업이 던진 예외는 그대로 던진다 */
    public void run() {
        Class<?> type;
        try {
            type = Class.forName(JOB, true, context.getClassLoader());
        } catch (ClassNotFoundException e) {
            throw new IllegalStateException("서버에 " + JOB + "가 없다", e);
        }
        Object bean = context.getBean(type);
        Method run;
        try {
            run = type.getDeclaredMethod("run");
            run.setAccessible(true);
        } catch (NoSuchMethodException e) {
            throw new IllegalStateException(JOB + "에 run()이 없다", e);
        }
        try {
            run.invoke(bean);
        } catch (InvocationTargetException e) {
            Throwable cause = e.getCause();
            if (cause instanceof RuntimeException runtime) {
                throw runtime;
            }
            if (cause instanceof Error error) {
                throw error;
            }
            throw new IllegalStateException("run()이 실패했다", cause);
        } catch (IllegalAccessException e) {
            throw new IllegalStateException("run()을 부를 수 없다", e);
        }
    }
}
