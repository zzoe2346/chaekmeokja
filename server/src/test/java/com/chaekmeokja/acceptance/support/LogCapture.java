package com.chaekmeokja.acceptance.support;

import ch.qos.logback.classic.Logger;
import ch.qos.logback.classic.spi.ILoggingEvent;
import ch.qos.logback.classic.spi.IThrowableProxy;
import ch.qos.logback.core.read.ListAppender;
import java.util.List;
import java.util.stream.Collectors;
import org.slf4j.LoggerFactory;

/**
 * 서버가 남긴 로그를 모은다. "로그에 문장 본문을 남기지 않는다"는 HTTP로 볼 수 없어서, 같은 JVM에서 도는 서버의
 * 루트 로거(logback)에 목록 appender를 붙여 본다. 모든 스레드의 로그를 받는다.
 * <p>
 * 쓰는 법: {@code try (LogCapture logs = LogCapture.start()) { ... } logs.text()}. 모으는 것이 실제로 도는지는
 * {@link #mark(String)}로 남긴 표시가 {@link #text()}에 있는지로 확인한다.
 */
public final class LogCapture implements AutoCloseable {

    private final Logger root;

    private final ListAppender<ILoggingEvent> appender = new ListAppender<>();

    private LogCapture(Logger root) {
        this.root = root;
    }

    public static LogCapture start() {
        Logger root = (Logger) LoggerFactory.getLogger(org.slf4j.Logger.ROOT_LOGGER_NAME);
        LogCapture capture = new LogCapture(root);
        capture.appender.setContext(root.getLoggerContext());
        capture.appender.start();
        root.addAppender(capture.appender);
        return capture;
    }

    /** 이 글을 INFO 로그로 남긴다. 모으기가 도는지 보는 표시 */
    public void mark(String text) {
        LoggerFactory.getLogger(LogCapture.class).info(text);
    }

    /** 모은 로그 모두: 메시지와 예외(원인까지)의 클래스·메시지, MDC 값 */
    public String text() {
        List<ILoggingEvent> events = List.copyOf(appender.list);
        return events.stream().map(LogCapture::render).collect(Collectors.joining("\n"));
    }

    /**
     * 모은 로그 가운데 이 수준({@code WARN}, {@code ERROR} 등) 이상인 줄만, 한 줄에 하나씩 {@link #text()}와 같은 모양으로.
     * "실패 로그는 한 줄"처럼 수준과 줄 수를 보는 테스트가 쓴다
     */
    public List<String> atLeast(String level) {
        ch.qos.logback.classic.Level threshold = ch.qos.logback.classic.Level.toLevel(level);
        return List.copyOf(appender.list).stream()
                .filter(event -> event.getLevel().isGreaterOrEqual(threshold))
                .map(LogCapture::render)
                .toList();
    }

    private static String render(ILoggingEvent event) {
        StringBuilder line =
                new StringBuilder(event.getLoggerName()).append(' ').append(event.getFormattedMessage());
        event.getMDCPropertyMap()
                .forEach((k, v) -> line.append(' ').append(k).append('=').append(v));
        for (IThrowableProxy t = event.getThrowableProxy(); t != null; t = t.getCause()) {
            line.append(" | ").append(t.getClassName()).append(": ").append(t.getMessage());
        }
        return line.toString();
    }

    @Override
    public void close() {
        root.detachAppender(appender);
        appender.stop();
    }
}
