package com.chaekmeokja.acceptance.support;

import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.InputStream;
import java.math.BigInteger;
import java.net.InetSocketAddress;
import java.net.URLDecoder;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.MessageDigest;
import java.security.PrivateKey;
import java.security.Signature;
import java.security.interfaces.RSAPublicKey;
import java.security.spec.ECGenParameterSpec;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.Executors;
import java.util.concurrent.ThreadLocalRandom;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 애플을 흉내 내는 HTTP 서버. 인수 테스트는 실제 공급자에 갈 수 없어서, 서버가 공급자에 묻는 주소를
 * 이 서버로 돌린다({@link #serverProperties()}). 서버 코드를 흉내 내지 않고 공급자의 HTTP 응답을 흉내 내므로,
 * 서버의 진짜 검증 코드(서명, 발급자, 대상, 만료, nonce, 코드 교환)가 그대로 돈다.
 * <p>
 * 흉내 내는 것(각 공급자 공식 문서의 모양):
 * <ul>
 * <li>애플: 공개키 {@code GET /auth/keys}(JWKS), identityToken(RS256, iss {@code https://appleid.apple.com}, aud = client-id,
 * nonce = 앱이 보낸 nonce의 SHA-256 16진수), 코드 교환 {@code POST /auth/token}(client_secret은 ES256 JWT, 한 코드는 한 번만),
 * 토큰 해지 {@code POST /auth/revoke}(교환으로 준 refresh_token, token_type_hint {@code refresh_token})</li>
 * </ul>
 * 이 단계는 애플만 실제로 검증한다. 카카오·구글·네이버는 그 공급자를 붙일 때 여기에 더한다.
 * 토큰의 iat·exp와 client_secret 만료는 {@link TestClock}으로 본다. 서버와 같은 시계라 시간을 움직여도 어긋나지 않는다.
 * <p>
 * 서버 설정 이름({@link #serverProperties()})은 구현이 따라야 할 약속이다. 인수 테스트가 잠기면 함께 잠긴다.
 */
public final class FakeProviders {

    public static final String APPLE_ISSUER = "https://appleid.apple.com";

    static final String APPLE_CLIENT_ID = "app.chaekmeokja.test";

    static final String APPLE_TEAM_ID = "TEAM123456";

    static final String APPLE_KEY_ID = "KEY1234567";

    private static final FakeProviders SHARED = new FakeProviders(TestClock.shared());

    private static final JsonMapper JSON = JsonMapper.builder().build();

    private static final Base64.Encoder B64URL = Base64.getUrlEncoder().withoutPadding();

    private final TestClock clock;

    private final HttpServer server;

    private final KeyPair appleSigningKey = rsa();

    /** 공급자 공개키 목록에 없는 키. "서명이 틀린 토큰"을 만든다 */
    private final KeyPair strangerKey = rsa();

    /** 서버가 애플 client_secret을 서명하는 키(애플 개발자 계정의 .p8에 해당). 공개키로 교환 요청을 검증한다 */
    private final KeyPair appleClientKey = ec();

    private final Map<String, ProviderUser> issuedAppleCodes = new ConcurrentHashMap<>();

    private final Set<String> usedAppleCodes = ConcurrentHashMap.newKeySet();

    private final List<String> exchangedAppleCodes = new CopyOnWriteArrayList<>();

    /** 코드 교환으로 서버에 준 애플 리프레시 토큰. 계정 삭제 때 서버가 이 토큰으로 해지를 부른다(D01) */
    private final Map<String, ProviderUser> issuedAppleRefreshTokens = new ConcurrentHashMap<>();

    private final List<ProviderUser> revokedAppleUsers = new CopyOnWriteArrayList<>();

    /** 켜면 애플 토큰 해지가 500을 준다(애플 장애). 테스트마다 꺼진 채로 시작한다({@link #reset()}) */
    private volatile boolean appleRevokeFails;

    private FakeProviders(TestClock clock) {
        this.clock = clock;
        try {
            server = HttpServer.create(new InetSocketAddress("localhost", 0), 0);
        } catch (IOException e) {
            throw new IllegalStateException("가짜 공급자 서버를 띄우지 못했다", e);
        }
        server.createContext("/apple/auth/keys", ex -> respond(ex, 200, jwks(appleSigningKey, "apple-key")));
        server.createContext("/apple/auth/token", this::appleToken);
        server.createContext("/apple/auth/revoke", this::appleRevoke);
        // 동시 요청 테스트에서 서버가 공급자를 여러 번 동시에 부른다
        server.setExecutor(Executors.newCachedThreadPool(r -> {
            Thread t = new Thread(r, "fake-providers");
            t.setDaemon(true);
            return t;
        }));
        server.start();
    }

    static FakeProviders shared() {
        return SHARED;
    }

    /**
     * 서버가 공급자에 묻는 주소와 앱 식별 값. 구현은 이 이름의 설정을 읽어야 한다(기본값은 실제 공급자 주소).
     */
    Map<String, String> serverProperties() {
        String base = "http://localhost:" + server.getAddress().getPort();
        Map<String, String> p = new LinkedHashMap<>();
        p.put("chaekmeokja.auth.apple.client-id", APPLE_CLIENT_ID);
        p.put("chaekmeokja.auth.apple.team-id", APPLE_TEAM_ID);
        p.put("chaekmeokja.auth.apple.key-id", APPLE_KEY_ID);
        p.put("chaekmeokja.auth.apple.private-key", pem(appleClientKey.getPrivate()));
        p.put("chaekmeokja.auth.apple.jwks-uri", base + "/apple/auth/keys");
        p.put("chaekmeokja.auth.apple.token-uri", base + "/apple/auth/token");
        p.put("chaekmeokja.auth.apple.revoke-uri", base + "/apple/auth/revoke");
        return p;
    }

    // ---- 공급자 사용자 ----

    /** 이 공급자에 처음 가입하는 사용자. 이메일은 테스트마다 겹치지 않는 주소. 지금은 {@code apple}만 받는다 */
    public ProviderUser newUser(String provider) {
        return newUser(provider, uniqueEmail());
    }

    /** 이메일을 정해 만든다. {@code null}이면 토큰에 이메일이 없는 사용자(앱이 이메일 범위를 요청하지 않은 경우) */
    public ProviderUser newUser(String provider, String email) {
        requireApple(provider);
        String id = "000" + ThreadLocalRandom.current().nextInt(100_000, 999_999) + "." + hex(16) + ".0123";
        return new ProviderUser(provider, id, email);
    }

    /** 애플 "이메일 가리기"를 고른 사용자. 이메일은 사람마다 다른 대리 주소다 */
    public ProviderUser newApplePrivateRelayUser() {
        return newUser("apple", hex(10) + "@privaterelay.appleid.com");
    }

    public static String uniqueEmail() {
        return "reader-" + hex(12) + "@example.com";
    }

    // ---- 로그인 요청 본문(POST /auth/{provider}/login) ----

    /** 앱이 공급자 SDK로 방금 받은 값으로 만든 정상 로그인 본문 */
    public Map<String, Object> loginBody(ProviderUser user) {
        requireApple(user.provider());
        return appleLoginBody(user, appleSigningKey, APPLE_CLIENT_ID, Duration.ofMinutes(10), false);
    }

    /** 애플 공개키 목록에 없는 키로 서명한 identityToken */
    public Map<String, Object> loginBodySignedByUnknownKey(ProviderUser user) {
        requireApple(user.provider());
        return appleLoginBody(user, strangerKey, APPLE_CLIENT_ID, Duration.ofMinutes(10), false);
    }

    /** 10분 전에 만료된 identityToken. 서버가 시계 오차를 조금 봐줘도 만료로 보이게 넉넉히 지난 값 */
    public Map<String, Object> expiredLoginBody(ProviderUser user) {
        requireApple(user.provider());
        return appleLoginBody(user, appleSigningKey, APPLE_CLIENT_ID, Duration.ofMinutes(-10), false);
    }

    /** 다른 앱(aud)에 발급된 identityToken */
    public Map<String, Object> loginBodyForOtherApp(ProviderUser user) {
        requireApple(user.provider());
        return appleLoginBody(user, appleSigningKey, "com.other.app", Duration.ofMinutes(10), false);
    }

    /** identityToken의 nonce가 본문의 nonce와 맞지 않는 애플 로그인(다른 로그인 시도의 토큰을 가져다 쓴 경우) */
    public Map<String, Object> appleLoginBodyWithWrongNonce(ProviderUser user) {
        return appleLoginBody(user, appleSigningKey, APPLE_CLIENT_ID, Duration.ofMinutes(10), true);
    }

    /** 애플이 발급하지 않은 authorizationCode를 담은 애플 로그인. identityToken은 정상이다 */
    public Map<String, Object> appleLoginBodyWithUnknownCode(ProviderUser user) {
        Map<String, Object> body = new LinkedHashMap<>(loginBody(user));
        body.put("authorizationCode", "c" + hex(30));
        return body;
    }

    /** 서버가 애플 토큰 API로 교환에 성공한 authorizationCode 목록(올바른 client_secret으로, 한 번씩) */
    public List<String> exchangedAppleCodes() {
        return List.copyOf(exchangedAppleCodes);
    }

    /** 서버가 애플 토큰 해지 API로 해지에 성공한 사용자, 요청마다 한 번씩(올바른 client_secret, 교환 때 준 refresh_token, hint refresh_token) */
    public List<ProviderUser> revokedAppleUsers() {
        return List.copyOf(revokedAppleUsers);
    }

    /** 이제부터 애플 토큰 해지가 500 server_error를 준다. 해지 목록에는 남지 않는다 */
    public void failAppleRevoke() {
        appleRevokeFails = true;
    }

    /** 테스트마다 부른다. 실패 모드를 끈다 */
    void reset() {
        appleRevokeFails = false;
    }

    // ---- 토큰 만들기 ----

    private Map<String, Object> appleLoginBody(
            ProviderUser user, KeyPair key, String audience, Duration validFor, boolean wrongNonce) {
        String nonce = hex(16);
        String signedNonce = sha256Hex(wrongNonce ? nonce + "-other" : nonce);
        Instant now = clock.now();
        Map<String, Object> claims = new LinkedHashMap<>();
        claims.put("iss", APPLE_ISSUER);
        claims.put("aud", audience);
        claims.put("iat", now.getEpochSecond());
        claims.put("exp", now.plus(validFor).getEpochSecond());
        claims.put("sub", user.id());
        claims.put("nonce", signedNonce);
        claims.put("nonce_supported", true);
        if (user.email() != null) {
            claims.put("email", user.email());
            claims.put("email_verified", true);
            claims.put("is_private_email", user.email().endsWith("@privaterelay.appleid.com"));
        }
        String code = "c" + hex(30);
        issuedAppleCodes.put(code, user);
        return Map.of(
                "token",
                jwt("RS256", "apple-key", claims, key.getPrivate()),
                "authorizationCode",
                code,
                "nonce",
                nonce);
    }

    // ---- 공급자 HTTP 응답 ----

    private void appleToken(HttpExchange ex) throws IOException {
        Map<String, String> form = form(ex.getRequestBody());
        if (!"POST".equals(ex.getRequestMethod()) || !"authorization_code".equals(form.get("grant_type"))) {
            respond(ex, 400, Map.of("error", "unsupported_grant_type"));
            return;
        }
        if (!APPLE_CLIENT_ID.equals(form.get("client_id")) || !validAppleClientSecret(form.get("client_secret"))) {
            respond(ex, 400, Map.of("error", "invalid_client"));
            return;
        }
        String code = form.get("code");
        ProviderUser user = code == null ? null : issuedAppleCodes.get(code);
        if (user == null || !usedAppleCodes.add(code)) {
            respond(ex, 400, Map.of("error", "invalid_grant"));
            return;
        }
        exchangedAppleCodes.add(code);
        String refreshToken = "r" + hex(30);
        issuedAppleRefreshTokens.put(refreshToken, user);
        respond(
                ex,
                200,
                Map.of(
                        "access_token",
                        "a" + hex(20),
                        "token_type",
                        "Bearer",
                        "expires_in",
                        3600,
                        "refresh_token",
                        refreshToken,
                        "id_token",
                        (String) loginBody(user).get("token")));
    }

    /** 애플 토큰 해지: 성공하면 200, 본문 없음. 애플은 모르는 토큰에도 200을 주므로, 해지됐는지는 {@link #revokedAppleUsers()}로 본다 */
    private void appleRevoke(HttpExchange ex) throws IOException {
        Map<String, String> form = form(ex.getRequestBody());
        if (appleRevokeFails) {
            respond(ex, 500, Map.of("error", "server_error"));
            return;
        }
        if (!"POST".equals(ex.getRequestMethod())) {
            respond(ex, 400, Map.of("error", "invalid_request"));
            return;
        }
        if (!APPLE_CLIENT_ID.equals(form.get("client_id")) || !validAppleClientSecret(form.get("client_secret"))) {
            respond(ex, 400, Map.of("error", "invalid_client"));
            return;
        }
        // 토큰을 지우지 않고 요청마다 남긴다. 서버가 같은 토큰을 두 번 해지하면 두 번 남아 테스트가 알아챈다
        String token = form.get("token");
        ProviderUser user = token == null ? null : issuedAppleRefreshTokens.get(token);
        if (user != null && "refresh_token".equals(form.get("token_type_hint"))) {
            revokedAppleUsers.add(user);
        }
        ex.sendResponseHeaders(200, -1);
        ex.close();
    }

    /** 애플 규칙의 client_secret: ES256, kid = key-id, iss = team-id, sub = client-id, aud = 애플, 아직 만료 전 */
    private boolean validAppleClientSecret(String secret) {
        if (secret == null) {
            return false;
        }
        String[] parts = secret.split("\\.");
        if (parts.length != 3) {
            return false;
        }
        try {
            JsonNode header = JSON.readTree(Base64.getUrlDecoder().decode(parts[0]));
            JsonNode claims = JSON.readTree(Base64.getUrlDecoder().decode(parts[1]));
            Signature verifier = Signature.getInstance("SHA256withECDSAinP1363Format");
            verifier.initVerify(appleClientKey.getPublic());
            verifier.update((parts[0] + "." + parts[1]).getBytes(StandardCharsets.US_ASCII));
            return verifier.verify(Base64.getUrlDecoder().decode(parts[2]))
                    && "ES256".equals(header.path("alg").asString(""))
                    && APPLE_KEY_ID.equals(header.path("kid").asString(""))
                    && APPLE_TEAM_ID.equals(claims.path("iss").asString(""))
                    && APPLE_CLIENT_ID.equals(claims.path("sub").asString(""))
                    && APPLE_ISSUER.equals(claims.path("aud").asString(""))
                    && claims.path("exp").asLong(0) > clock.now().getEpochSecond();
        } catch (RuntimeException | GeneralSecurityException e) {
            return false;
        }
    }

    private static void respond(HttpExchange ex, int status, Object body) throws IOException {
        byte[] bytes = JSON.writeValueAsBytes(body);
        ex.getResponseHeaders().set("Content-Type", "application/json;charset=UTF-8");
        ex.sendResponseHeaders(status, bytes.length);
        try (var out = ex.getResponseBody()) {
            out.write(bytes);
        }
    }

    private static Map<String, String> form(InputStream in) throws IOException {
        Map<String, String> form = new LinkedHashMap<>();
        String body = new String(in.readAllBytes(), StandardCharsets.UTF_8);
        for (String pair : body.split("&")) {
            int eq = pair.indexOf('=');
            if (eq > 0) {
                form.put(
                        URLDecoder.decode(pair.substring(0, eq), StandardCharsets.UTF_8),
                        URLDecoder.decode(pair.substring(eq + 1), StandardCharsets.UTF_8));
            }
        }
        return form;
    }

    private static void requireApple(String provider) {
        if (!"apple".equals(provider)) {
            throw new IllegalArgumentException("이 단계의 가짜 공급자는 애플뿐이다: " + provider);
        }
    }

    // ---- JWT·키 ----

    private static String jwt(String alg, String kid, Map<String, Object> claims, PrivateKey key) {
        String header = B64URL.encodeToString(JSON.writeValueAsBytes(Map.of("alg", alg, "kid", kid, "typ", "JWT")));
        String payload = B64URL.encodeToString(JSON.writeValueAsBytes(claims));
        String signingInput = header + "." + payload;
        try {
            Signature signer = Signature.getInstance("SHA256withRSA");
            signer.initSign(key);
            signer.update(signingInput.getBytes(StandardCharsets.US_ASCII));
            return signingInput + "." + B64URL.encodeToString(signer.sign());
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private static Map<String, Object> jwks(KeyPair key, String kid) {
        RSAPublicKey pub = (RSAPublicKey) key.getPublic();
        return Map.of(
                "keys",
                List.of(Map.of(
                        "kty",
                        "RSA",
                        "kid",
                        kid,
                        "use",
                        "sig",
                        "alg",
                        "RS256",
                        "n",
                        B64URL.encodeToString(unsigned(pub.getModulus())),
                        "e",
                        B64URL.encodeToString(unsigned(pub.getPublicExponent())))));
    }

    private static byte[] unsigned(BigInteger value) {
        byte[] bytes = value.toByteArray();
        if (bytes.length > 1 && bytes[0] == 0) {
            byte[] trimmed = new byte[bytes.length - 1];
            System.arraycopy(bytes, 1, trimmed, 0, trimmed.length);
            return trimmed;
        }
        return bytes;
    }

    /** 애플 .p8 파일과 같은 PKCS#8 PEM */
    private static String pem(PrivateKey key) {
        String body = Base64.getMimeEncoder(64, "\n".getBytes(StandardCharsets.US_ASCII))
                .encodeToString(key.getEncoded());
        return "-----BEGIN PRIVATE KEY-----\n" + body + "\n-----END PRIVATE KEY-----\n";
    }

    private static KeyPair rsa() {
        try {
            KeyPairGenerator gen = KeyPairGenerator.getInstance("RSA");
            gen.initialize(2048);
            return gen.generateKeyPair();
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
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

    static String sha256Hex(String value) {
        try {
            return HexFormat.of()
                    .formatHex(MessageDigest.getInstance("SHA-256").digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException(e);
        }
    }

    private static String hex(int length) {
        return UUID.randomUUID()
                .toString()
                .replace("-", "")
                .concat(UUID.randomUUID().toString().replace("-", ""))
                .substring(0, length);
    }
}
