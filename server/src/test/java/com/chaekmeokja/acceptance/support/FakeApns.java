package com.chaekmeokja.acceptance.support;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.Signature;
import java.security.spec.ECGenParameterSpec;
import java.time.Duration;
import java.util.ArrayList;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 애플 푸시(APNs)를 흉내 내는 HTTP 서버( 머리말, ADR 0026).
 * 인수 테스트는 실제 APNs에 갈 수 없어서, 서버가 푸시를 보내는 주소({@code chaekmeokja.push.apns.base-url})를 이 서버로 돌린다.
 * 서버 코드를 흉내 내지 않고 APNs의 HTTP 응답을 흉내 내므로, 서버의 진짜 서명·헤더·본문·오류 처리 코드가 그대로 돈다.
 * <p>
 * 흉내 내는 것(애플 문서 "Sending notification requests to APNs"의 모양):
 * <ul>
 * <li>{@code POST /3/device/{deviceToken}}: 경로, 헤더, 본문을 요청마다 기록한다({@link #requests(String)})</li>
 * <li>성공은 200, 본문 없음, {@code apns-id} 헤더. 실패는 그 상태와 {@code {"reason": "..."}}({@link #respond})</li>
 * <li>{@code authorization: bearer <JWT>}: ES256 JWT를 이 서버의 테스트 공개키로 서명 확인하고, 헤더 {@code kid}·클레임 {@code iss}·{@code iat}를
 * 읽어 둔다({@link Jwt}). 서명이 틀려도 거절하지 않고 기록만 한다. 테스트가 {@link Jwt#verified()}로 본다</li>
 * <li>늦게 답하기: {@link #hold(String)}로 그 토큰의 요청을 테스트가 풀 때까지 붙잡는다(겹침 장면)</li>
 * </ul>
 * 평문 http이고 HTTP/1.1로 답한다(JDK {@code HttpServer}). 서버의 JDK {@code HttpClient}는 HTTP/2를 청해도 1.1 답을 받는다.
 * <p>
 * DB와 예약 작업은 테스트끼리 같이 쓰므로, 다른 테스트의 사용자도 같은 시각에 이 서버로 푸시를 받는다. 그래서 판정은 테스트가 만든 기기 토큰
 * ({@link #newToken()}, 테스트마다 새 임의 값)으로 걸러서 한다. 응답 모드와 기록은 테스트마다 지운다({@link #reset()}).
 * <p>
 * 서버 설정 이름({@link #serverProperties()})은 구현이 따라야 할 약속이다.
 */
public final class FakeApns {

    public static final String TEAM_ID = "APNSTEAM01";

    public static final String KEY_ID = "APNSKEY001";

    public static final String TOPIC = "app.chaekmeokja.test";

    /** 테스트를 빠르게 하려고 운영 5초보다 짧게 둔 요청 하나의 시간 초과 */
    public static final String TIMEOUT = "2s";

    private static final String PATH_PREFIX = "/3/device/";

    private static final Duration MAX_HOLD = Duration.ofSeconds(20);

    private static final FakeApns SHARED = new FakeApns();

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private final HttpServer server;

    /** 서버가 인증 토큰을 서명하는 키(애플 개발자 계정의 .p8에 해당) */
    private final KeyPair signingKey = ec();

    private final List<Request> requests = new CopyOnWriteArrayList<>();

    private final Map<String, Reply> replies = new ConcurrentHashMap<>();

    private final Map<String, Hold> holds = new ConcurrentHashMap<>();

    /** 답하지 않고 연결을 끊을 토큰({@link #disconnect(String)}) */
    private final Set<String> disconnects = ConcurrentHashMap.newKeySet();

    /** 받은 요청 하나. {@code headers}의 이름은 소문자 */
    public record Request(String token, String path, Map<String, String> headers, String body, Jwt jwt) {

        public String header(String name) {
            return headers.get(name.toLowerCase(Locale.ROOT));
        }

        /** 본문 JSON. 읽을 수 없으면 예외 */
        public JsonNode json() {
            return JSON.readTree(body);
        }
    }

    /**
     * {@code authorization: bearer} 뒤의 JWT. 읽을 수 없으면 {@code verified = false}이고 나머지는 빈 값이다.
     *
     * @param verified 이 서버의 테스트 공개키로 ES256 서명 확인을 통과했는지
     */
    public record Jwt(String raw, boolean verified, String alg, String kid, String iss, long iat) {}

    private record Reply(int status, String reason) {}

    /** 붙잡은 토큰. 그 토큰으로 온 요청은 {@link #release()}까지 답하지 않는다(최대 {@link #MAX_HOLD}) */
    public static final class Hold {

        private final AtomicInteger arrived = new AtomicInteger();

        private final CountDownLatch first = new CountDownLatch(1);

        private final CountDownLatch released = new CountDownLatch(1);

        /** 첫 요청이 올 때까지 기다린다. 오면 true, 그 안에 안 오면 false */
        public boolean awaitArrived(Duration timeout) {
            try {
                return first.await(timeout.toMillis(), TimeUnit.MILLISECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
                return false;
            }
        }

        /** 지금까지 붙잡힌 요청 수 */
        public int arrived() {
            return arrived.get();
        }

        /** 붙잡은 요청들에 200으로 답하게 한다 */
        public void release() {
            released.countDown();
        }

        private void await() {
            arrived.incrementAndGet();
            first.countDown();
            try {
                released.await(MAX_HOLD.toMillis(), TimeUnit.MILLISECONDS);
            } catch (InterruptedException e) {
                Thread.currentThread().interrupt();
            }
        }
    }

    private FakeApns() {
        try {
            server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        } catch (IOException e) {
            throw new IllegalStateException("가짜 APNs 서버를 띄우지 못했다", e);
        }
        server.createContext("/3/device", this::push);
        // 여러 기기·여러 tick이 동시에 부르고, 붙잡힌 요청이 다른 요청을 막지 않게 한다
        server.setExecutor(Executors.newCachedThreadPool(r -> {
            Thread t = new Thread(r, "fake-apns");
            t.setDaemon(true);
            return t;
        }));
        server.start();
    }

    static FakeApns shared() {
        return SHARED;
    }

    /** 서버가 APNs에 보내는 주소와 키. 구현은 이 이름의 설정을 읽어야 한다 */
    Map<String, String> serverProperties() {
        Map<String, String> p = new LinkedHashMap<>();
        p.put(
                "chaekmeokja.push.apns.base-url",
                "http://localhost:" + server.getAddress().getPort());
        p.put("chaekmeokja.push.apns.team-id", TEAM_ID);
        p.put("chaekmeokja.push.apns.key-id", KEY_ID);
        p.put("chaekmeokja.push.apns.private-key", pem(signingKey));
        p.put("chaekmeokja.push.apns.topic", TOPIC);
        p.put("chaekmeokja.push.apns.timeout", TIMEOUT);
        return p;
    }

    /** 테스트마다 부른다. 응답 모드를 지우고 붙잡은 요청을 풀고 기록을 지운다 */
    void reset() {
        replies.clear();
        holds.values().forEach(Hold::release);
        holds.clear();
        disconnects.clear();
        requests.clear();
    }

    /** 다른 테스트와 겹치지 않는 기기 토큰(APNs 기기 토큰처럼 16진수 64자) */
    public static String newToken() {
        return (UUID.randomUUID().toString() + UUID.randomUUID()).replace("-", "");
    }

    /** 이 기기 토큰 경로({@code /3/device/<token>})로 온 요청, 온 순서 */
    public List<Request> requests(String token) {
        List<Request> mine = new ArrayList<>();
        for (Request r : requests) {
            if (r.token().equals(token)) {
                mine.add(r);
            }
        }
        return mine;
    }

    /** 이 토큰들 경로로 온 요청 모두, 온 순서 */
    public List<Request> requests(List<String> tokens) {
        List<Request> mine = new ArrayList<>();
        for (Request r : requests) {
            if (tokens.contains(r.token())) {
                mine.add(r);
            }
        }
        return mine;
    }

    /** 이제부터 이 토큰으로 온 요청에 이 상태와 {@code {"reason": reason}}으로 답한다. 200이면 본문 없음 */
    public void respond(String token, int status, String reason) {
        replies.put(token, new Reply(status, reason));
    }

    /** 이제부터 이 토큰으로 온 요청을 테스트가 {@link Hold#release()}할 때까지 붙잡는다. 풀면 200 */
    public Hold hold(String token) {
        Hold hold = new Hold();
        holds.put(token, hold);
        return hold;
    }

    /**
     * 이제부터 이 토큰으로 온 요청에 답하지 않고 연결을 바로 끊는다. 서버의 HTTP 클라이언트는 응답 줄을 하나도 받지 못한 채 연결이 닫힌
     * {@code IOException}을 받는다(연결 실패 흉내). 가짜 서버 전체를 닫으면 같은 JVM의 다른 테스트가 함께 실패하므로
     * 토큰별로 끊는다. 요청은 기록된다
     */
    public void disconnect(String token) {
        disconnects.add(token);
    }

    // ---- APNs HTTP ----

    private void push(HttpExchange ex) throws IOException {
        try (ex) {
            String path = ex.getRequestURI().getRawPath();
            byte[] bytes = ex.getRequestBody().readAllBytes();
            if (!"POST".equals(ex.getRequestMethod()) || !path.startsWith(PATH_PREFIX)) {
                respond(ex, 405, "MethodNotAllowed");
                return;
            }
            String token = path.substring(PATH_PREFIX.length());
            Map<String, String> headers = new LinkedHashMap<>();
            ex.getRequestHeaders()
                    .forEach((name, values) ->
                            headers.put(name.toLowerCase(Locale.ROOT), values.isEmpty() ? null : values.get(0)));
            String authorization = headers.get("authorization");
            requests.add(
                    new Request(token, path, headers, new String(bytes, StandardCharsets.UTF_8), jwt(authorization)));

            if (disconnects.contains(token)) {
                // 응답 헤더를 보내지 않고 닫으면 JDK HttpServer가 연결을 끊는다
                return;
            }

            Hold hold = holds.get(token);
            if (hold != null) {
                hold.await();
                ok(ex);
                return;
            }
            Reply reply = replies.get(token);
            if (reply == null || reply.status() == 200) {
                ok(ex);
                return;
            }
            respond(ex, reply.status(), reply.reason());
        } catch (IOException e) {
            // 서버가 시간 초과로 먼저 끊으면 답을 쓰지 못한다. 기록은 이미 남았다
        }
    }

    private static void ok(HttpExchange ex) throws IOException {
        ex.getResponseHeaders().set("apns-id", UUID.randomUUID().toString().toUpperCase(Locale.ROOT));
        ex.sendResponseHeaders(200, -1);
    }

    private static void respond(HttpExchange ex, int status, String reason) throws IOException {
        byte[] bytes = JSON.writeValueAsBytes(Map.of("reason", reason));
        ex.getResponseHeaders().set("Content-Type", "application/json");
        ex.getResponseHeaders().set("apns-id", UUID.randomUUID().toString().toUpperCase(Locale.ROOT));
        ex.sendResponseHeaders(status, bytes.length);
        try (var out = ex.getResponseBody()) {
            out.write(bytes);
        }
    }

    // ---- JWT·키 ----

    private Jwt jwt(String authorization) {
        if (authorization == null || !authorization.regionMatches(true, 0, "bearer ", 0, 7)) {
            return new Jwt(authorization, false, "", "", "", 0);
        }
        String raw = authorization.substring(7).trim();
        String[] parts = raw.split("\\.");
        if (parts.length != 3) {
            return new Jwt(raw, false, "", "", "", 0);
        }
        try {
            JsonNode header = JSON.readTree(Base64.getUrlDecoder().decode(parts[0]));
            JsonNode claims = JSON.readTree(Base64.getUrlDecoder().decode(parts[1]));
            Signature verifier = Signature.getInstance("SHA256withECDSAinP1363Format");
            verifier.initVerify(signingKey.getPublic());
            verifier.update((parts[0] + "." + parts[1]).getBytes(StandardCharsets.US_ASCII));
            boolean verified = verifier.verify(Base64.getUrlDecoder().decode(parts[2]));
            return new Jwt(
                    raw,
                    verified,
                    header.path("alg").asString(""),
                    header.path("kid").asString(""),
                    claims.path("iss").asString(""),
                    claims.path("iat").asLong(0));
        } catch (RuntimeException | GeneralSecurityException e) {
            return new Jwt(raw, false, "", "", "", 0);
        }
    }

    /** 애플 .p8 파일과 같은 PKCS#8 PEM */
    private static String pem(KeyPair key) {
        String body = Base64.getMimeEncoder(64, "\n".getBytes(StandardCharsets.US_ASCII))
                .encodeToString(key.getPrivate().getEncoded());
        return "-----BEGIN PRIVATE KEY-----\n" + body + "\n-----END PRIVATE KEY-----\n";
    }

    private static KeyPair ec() {
        try {
            KeyPairGenerator gen = KeyPairGenerator.getInstance("EC");
            gen.initialize(new ECGenParameterSpec("secp256r1"));
            return gen.generateKeyPair();
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }
}
