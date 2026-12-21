package com.chaekmeokja.acceptance.support;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import tools.jackson.databind.json.JsonMapper;

/**
 * 카카오 책 검색 API({@code GET /v3/search/book})를 흉내 내는 HTTP 서버. 인수 테스트는 실제 카카오에 갈 수 없어서 서버가 부르는 주소
 * ({@code chaekmeokja.book-search.base-url})를 이 서버로 돌린다. 모든 컨텍스트가 같은 가짜를 쓴다({@link AcceptanceTest}).
 * 서버 클래스를 쓰지 않으므로 서버의 실제 호출·응답 해석 코드가 그대로 돈다.
 * <p>
 * 흉내 내는 것: 200 + {@code {"documents": [...], "meta": {...}}}(카카오 문서의 칸 이름 그대로), 실패 상태와
 * {@code {"errorType", "message"}}, 늦게 답하기. 요청마다 쿼리 값과 {@code Authorization}을 기록한다.
 * <p>
 * 테스트마다 처음으로 돌아간다({@link #reset()}): 빈 documents로 답하고 기록이 없다.
 */
public final class FakeKakaoBooks {

    /** 테스트가 넣는 카카오 키. 진짜 키 모양이 아니게 {@code fake-}로 시작한다 */
    public static final String API_KEY = "fake-kakao-rest-key";

    /** 테스트를 빠르게 하려고 운영 3초보다 짧게 둔 제한 시간 */
    public static final String TIMEOUT = "1s";

    /** 늦게 답할 때 붙잡는 최대 시간. 서버 제한 시간({@link #TIMEOUT})보다 넉넉히 길다 */
    private static final Duration MAX_HOLD = Duration.ofSeconds(10);

    private static final FakeKakaoBooks SHARED = new FakeKakaoBooks();

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final HttpServer server;

    private final List<Request> requests = new CopyOnWriteArrayList<>();

    private volatile List<Map<String, Object>> documents = List.of();

    private volatile int failStatus;

    private volatile CountDownLatch hold;

    /** 받은 요청 하나. 쿼리 값은 디코딩한 것 */
    public record Request(Map<String, String> query, String authorization) {}

    private FakeKakaoBooks() {
        try {
            server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        } catch (IOException e) {
            throw new IllegalStateException("가짜 카카오 서버를 띄우지 못했다", e);
        }
        server.createContext("/v3/search/book", this::search);
        server.setExecutor(Executors.newCachedThreadPool(r -> {
            Thread t = new Thread(r, "fake-kakao");
            t.setDaemon(true);
            return t;
        }));
        server.start();
    }

    static FakeKakaoBooks shared() {
        return SHARED;
    }

    /** 서버가 카카오를 부르는 주소·키·제한 시간. 구현은 이 이름의 설정을 읽어야 한다 */
    Map<String, String> serverProperties() {
        Map<String, String> p = new LinkedHashMap<>();
        p.put(
                "chaekmeokja.book-search.base-url",
                "http://localhost:" + server.getAddress().getPort());
        p.put("chaekmeokja.book-search.api-key", API_KEY);
        p.put("chaekmeokja.book-search.timeout", TIMEOUT);
        return p;
    }

    /** 테스트마다 부른다. 붙잡은 요청을 풀고 답과 기록을 지운다 */
    void reset() {
        CountDownLatch h = hold;
        if (h != null) {
            h.countDown();
        }
        hold = null;
        failStatus = 0;
        documents = List.of();
        requests.clear();
    }

    /** 이제부터 이 documents로 답한다. 칸 이름은 카카오 응답 그대로({@link #document}) */
    public void answer(List<Map<String, Object>> documents) {
        this.documents = List.copyOf(documents);
    }

    /** 이제부터 이 상태로 실패한다 */
    public void fail(int status) {
        this.failStatus = status;
    }

    /** 이제부터 답하지 않고 붙잡는다(최대 {@link #MAX_HOLD}). 서버의 제한 시간이 먼저 끝난다 */
    public void holdReplies() {
        this.hold = new CountDownLatch(1);
    }

    /** 지금까지 받은 요청, 온 순서 */
    public List<Request> requests() {
        return List.copyOf(requests);
    }

    /** 카카오 documents 한 칸. 쓰지 않는 칸(contents, price 등)도 실제처럼 넣는다 */
    public static Map<String, Object> document(
            String title, List<String> authors, String publisher, String isbn, String thumbnail) {
        Map<String, Object> d = new LinkedHashMap<>();
        d.put("title", title);
        d.put("contents", "책 소개 글");
        d.put("url", "https://search.daum.net/search?w=bookpage");
        d.put("isbn", isbn);
        d.put("datetime", "2020-01-01T00:00:00.000+09:00");
        d.put("authors", authors);
        d.put("publisher", publisher);
        d.put("translators", List.of());
        d.put("price", 15000);
        d.put("sale_price", 13500);
        d.put("thumbnail", thumbnail);
        d.put("status", "정상판매");
        return d;
    }

    private void search(HttpExchange ex) throws IOException {
        try (ex) {
            requests.add(new Request(
                    query(ex.getRequestURI().getRawQuery()),
                    ex.getRequestHeaders().getFirst("Authorization")));
            CountDownLatch h = hold;
            if (h != null) {
                try {
                    h.await(MAX_HOLD.toMillis(), TimeUnit.MILLISECONDS);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }
            if (failStatus != 0) {
                write(ex, failStatus, Map.of("errorType", "InternalError", "message", "fake failure"));
                return;
            }
            List<Map<String, Object>> docs = documents;
            write(
                    ex,
                    200,
                    Map.of(
                            "documents",
                            docs,
                            "meta",
                            Map.of("total_count", docs.size(), "pageable_count", docs.size(), "is_end", true)));
        } catch (IOException e) {
            // 서버가 시간 초과로 먼저 끊으면 답을 쓰지 못한다. 기록은 이미 남았다
        }
    }

    private static void write(HttpExchange ex, int status, Object body) throws IOException {
        byte[] bytes = JSON.writeValueAsBytes(body);
        ex.getResponseHeaders().set("Content-Type", "application/json;charset=UTF-8");
        ex.sendResponseHeaders(status, bytes.length);
        try (OutputStream out = ex.getResponseBody()) {
            out.write(bytes);
        }
    }

    private static Map<String, String> query(String raw) {
        Map<String, String> values = new LinkedHashMap<>();
        if (raw == null || raw.isEmpty()) {
            return values;
        }
        for (String pair : raw.split("&")) {
            int eq = pair.indexOf('=');
            String key = eq < 0 ? pair : pair.substring(0, eq);
            String value = eq < 0 ? "" : pair.substring(eq + 1);
            values.put(
                    URLDecoder.decode(key, StandardCharsets.UTF_8), URLDecoder.decode(value, StandardCharsets.UTF_8));
        }
        return values;
    }
}
