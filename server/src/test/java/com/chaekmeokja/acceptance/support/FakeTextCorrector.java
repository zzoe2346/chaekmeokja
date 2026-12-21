package com.chaekmeokja.acceptance.support;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Queue;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.Executors;
import java.util.concurrent.atomic.AtomicInteger;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * AI로 고치기 LLM의 가짜( 머리말의 "테스트용 TextCorrector"). 인수 테스트는
 * 실제 Anthropic API를 부를 수 없어서({@code Deferred}) Anthropic Messages API({@code POST /v1/messages})를 흉내 내는 HTTP 서버를 띄우고,
 * 서버가 그 주소를 부르게 한다({@link TextCorrectorTest}, 설정 {@code chaekmeokja.llm.base-url}). 서버 클래스는 쓰지 않는다. 서버의 실제
 * Anthropic 호출 코드(SDK, 프롬프트, 응답 해석)가 그대로 돈다.
 * <p>
 * <b>서버가 보내는 사용자 메시지 모양</b>(서버 구현이 이것을 따른다). 지시문은 시스템 프롬프트({@code system})에 두고, 사용자 메시지에는
 * 아래 줄만 둔다.
 * <pre>
 * 고칠 글: &lt;지금 보이는 글&gt;
 * 맥락: &lt;맥락 문장 글&gt;
 * 맥락: &lt;맥락 문장 글&gt;
 * </pre>
 * <ul>
 * <li>{@code 고칠 글: } 줄은 하나다. 글은 고친 글이 있으면 그것, 없으면 원문이다</li>
 * <li>{@code 맥락: } 줄은 맥락 문장 하나마다 한 줄, 페이지 문장 {@code idx} 오름차순이다. 맥락이 없으면(직접 입력, 범위 밖) 줄이 없다</li>
 * <li>글 안의 줄바꿈은 공백 하나로 바꿔 한 줄에 쓴다</li>
 * </ul>
 * 응답은 Anthropic Messages 응답의 {@code text} 블록 하나이고, 글은 고친 글 그대로다(JSON이나 설명을 붙이지 않는다). 서버는 그 글의 앞뒤
 * 공백을 지우고 검증한다. 실패는 HTTP 500({@code api_error})이다.
 * <p>
 * 받은 요청의 사용자 메시지에서 고칠 글과 맥락 줄을 읽어 {@link Request}로 남긴다. 서버가 메시지 모양을 바꾸면 이 읽기도 같이 바꾼다.
 * <p>
 * 할 수 있는 것: 정한 답 주기, 받은 고칠 글을 그대로 돌려주기({@link #echo()}), 답하기 전에 실제 시간으로 기다리기, 실패하기, 받은 입력과 호출 수
 * 기록. 제한 시간은 서버가 실제 경과 시간으로 거므로 기다림은 {@link TestClock}이 아니라 실제 시간이다.
 * <p>
 * 한 번만 쓰는 동작({@code …Next})을 차례로 쓰고, 다 쓰면 늘 쓰는 동작({@link #answer}·{@link #echo}·{@link #failAlways})을 쓴다. 테스트마다
 * 처음으로 돌아가며({@link #reset()}), 처음 동작은 실패다(답을 정하지 않은 테스트가 우연히 통과하지 않게).
 */
public final class FakeTextCorrector {

    private static final FakeTextCorrector SHARED = new FakeTextCorrector();

    private static final String TARGET = "고칠 글: ";

    private static final String CONTEXT = "맥락: ";

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final Queue<Behavior> next = new ConcurrentLinkedQueue<>();

    private final List<Request> requests = new CopyOnWriteArrayList<>();

    private final AtomicInteger calls = new AtomicInteger();

    private final HttpServer server;

    private volatile Behavior always = Behavior.failing();

    private FakeTextCorrector() {
        try {
            server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        } catch (IOException e) {
            throw new IllegalStateException("가짜 교정 LLM 서버를 띄우지 못했다", e);
        }
        server.createContext("/v1/messages", this::messages);
        // 동시 요청 테스트에서 서버가 LLM을 여러 번 동시에 부르고, 기다리는 호출이 스레드를 잡고 있다
        server.setExecutor(Executors.newCachedThreadPool(r -> {
            Thread t = new Thread(r, "fake-corrector");
            t.setDaemon(true);
            return t;
        }));
        server.start();
    }

    static FakeTextCorrector shared() {
        return SHARED;
    }

    /** 서버가 부를 주소({@code chaekmeokja.llm.base-url}) */
    String baseUrl() {
        return "http://localhost:" + server.getAddress().getPort();
    }

    /**
     * 서버가 LLM에 준 입력.
     *
     * @param target {@code 고칠 글: } 줄의 글. 줄이 없으면 null
     * @param contexts {@code 맥락: } 줄의 글, 나온 순서대로
     * @param body 받은 요청 본문 그대로(시스템 프롬프트 포함)
     */
    public record Request(String target, List<String> contexts, String body) {

        /** 입력에 든 글 모두(고칠 글, 맥락, 요청 본문 전체) */
        public List<String> allTexts() {
            List<String> all = new ArrayList<>();
            if (target != null) {
                all.add(target);
            }
            all.addAll(contexts);
            all.add(body);
            return all;
        }
    }

    // ---- 동작 정하기 ----

    /** 앞으로 모든 호출이 바로 이 글을 돌려준다 */
    public void answer(String text) {
        always = Behavior.answering(text, Duration.ZERO);
    }

    /** 앞으로 모든 호출이 받은 고칠 글을 그대로 돌려준다(고칠 것이 없다는 답) */
    public void echo() {
        always = Behavior.echoing();
    }

    /** 앞으로 모든 호출이 실패한다(HTTP 500) */
    public void failAlways() {
        always = Behavior.failing();
    }

    /** 다음 호출 한 번은 이 글을 돌려준다 */
    public void answerNext(String text) {
        next.add(Behavior.answering(text, Duration.ZERO));
    }

    /** 다음 호출 한 번은 이만큼(실제 시간) 기다린 뒤 이 글을 돌려준다 */
    public void delayNext(Duration delay, String text) {
        next.add(Behavior.answering(text, delay));
    }

    /** 다음 호출 한 번은 실패한다(HTTP 500) */
    public void failNext() {
        next.add(Behavior.failing());
    }

    // ---- 기록 ----

    /** 서버가 부른 횟수 */
    public int calls() {
        return calls.get();
    }

    /** 서버가 준 입력, 부른 순서대로 */
    public List<Request> requests() {
        return List.copyOf(requests);
    }

    /** 마지막 입력 */
    public Request lastRequest() {
        if (requests.isEmpty()) {
            throw new IllegalStateException("서버가 가짜 교정 LLM을 부르지 않았다");
        }
        return requests.get(requests.size() - 1);
    }

    void reset() {
        next.clear();
        requests.clear();
        calls.set(0);
        always = Behavior.failing();
    }

    // ---- 서버가 부르는 곳 ----

    private void messages(HttpExchange ex) throws IOException {
        try (ex) {
            String body = new String(ex.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
            calls.incrementAndGet();
            Request request = parse(body);
            requests.add(request);
            Behavior behavior = next.poll();
            if (behavior == null) {
                behavior = always;
            }
            behavior.await();
            if (behavior.fails()) {
                respond(
                        ex,
                        500,
                        Map.of("type", "error", "error", Map.of("type", "api_error", "message", "가짜 교정 LLM: 실패")));
                return;
            }
            String text = behavior.echoes() ? (request.target() == null ? "" : request.target()) : behavior.text();
            respond(ex, 200, message(text));
        }
    }

    private static Request parse(String body) {
        JsonNode root = JSON.readTree(body);
        StringBuilder text = new StringBuilder();
        for (JsonNode m : root.path("messages")) {
            if (!"user".equals(m.path("role").asString())) {
                continue;
            }
            JsonNode content = m.path("content");
            if (content.isString()) {
                text.append(content.asString()).append('\n');
            } else {
                content.forEach(
                        block -> text.append(block.path("text").asString()).append('\n'));
            }
        }
        String target = null;
        List<String> contexts = new ArrayList<>();
        for (String line : text.toString().split("\n")) {
            if (line.startsWith(TARGET) && target == null) {
                target = line.substring(TARGET.length());
            } else if (line.startsWith(CONTEXT)) {
                contexts.add(line.substring(CONTEXT.length()));
            }
        }
        return new Request(target, List.copyOf(contexts), body);
    }

    /** Anthropic Messages API 응답 모양. 글은 고친 글 그대로 */
    private static Map<String, Object> message(String corrected) {
        Map<String, Object> text = new LinkedHashMap<>();
        text.put("type", "text");
        text.put("text", corrected);
        text.put("citations", null);
        Map<String, Object> usage = new LinkedHashMap<>();
        usage.put("input_tokens", 10);
        usage.put("output_tokens", 10);
        usage.put("cache_creation_input_tokens", null);
        usage.put("cache_read_input_tokens", null);
        usage.put("server_tool_use", null);
        usage.put("service_tier", null);
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("id", "msg_fake");
        m.put("type", "message");
        m.put("role", "assistant");
        m.put("model", "fake");
        m.put("content", List.of(text));
        m.put("stop_reason", "end_turn");
        m.put("stop_sequence", null);
        m.put("container", null);
        m.put("usage", usage);
        return m;
    }

    private static void respond(HttpExchange ex, int status, Object body) throws IOException {
        byte[] bytes = JSON.writeValueAsBytes(body);
        ex.getResponseHeaders().set("Content-Type", "application/json");
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream out = ex.getResponseBody()) {
            out.write(bytes);
        } catch (IOException e) {
            // 서버가 제한 시간이 지나 먼저 끊었다
        }
    }

    private record Behavior(boolean fails, boolean echoes, String text, Duration delay) {

        static Behavior failing() {
            return new Behavior(true, false, null, Duration.ZERO);
        }

        static Behavior echoing() {
            return new Behavior(false, true, null, Duration.ZERO);
        }

        static Behavior answering(String text, Duration delay) {
            return new Behavior(false, false, text, delay);
        }

        void await() {
            if (delay.isZero()) {
                return;
            }
            try {
                Thread.sleep(delay.toMillis());
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                throw new IllegalStateException("가짜 교정 LLM: 기다리다 끊겼다", e);
            }
        }
    }
}
