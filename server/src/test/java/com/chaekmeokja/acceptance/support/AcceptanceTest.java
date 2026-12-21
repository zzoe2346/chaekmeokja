package com.chaekmeokja.acceptance.support;

import com.chaekmeokja.TestcontainersConfiguration;
import java.net.URI;
import java.time.Clock;
import java.util.Map;
import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;
import org.springframework.context.annotation.Primary;
import org.springframework.http.MediaType;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * 인수 테스트의 바탕. 실제 포트로 서버를 띄우고(Testcontainers DB), HTTP 요청만으로 확인한다.
 * <p>
 * 인수 테스트는 이 패키지(acceptance.support) 밖의 서버 클래스를 import하지 않는다(ArchitectureRulesTest).
 * API로 만들 수 없는 사전 상태(자동 종료, 워커 결과)가 필요하면 이 패키지에 도우미를 두고 이유를 주석에 적는다.
 * <p>
 * 경로는 API 문서 그대로 쓴다: {@code api().get().uri("/app-config")}는 {@code /v1/app-config}로 간다.
 * <p>
 * API만으로 만들 수 없어 여기서 대신하는 것:
 * <ul>
 * <li>소셜 공급자: 실제 애플·카카오·구글·네이버에 갈 수 없어 {@link FakeProviders}(HTTP 서버)로 돌린다. 로그인 자체는 API로 한다</li>
 * <li>공급자 장애: 애플 토큰 해지 실패 같은 장면은 {@link FakeProviders}의 실패 모드로 만든다. 테스트마다 꺼진다</li>
 * <li>시간: 토큰 만료처럼 시간이 지나야 보이는 규칙은 {@link TestClock}을 서버 시계로 끼워 움직인다. 테스트마다 처음 시각으로 돌아간다.
 * 액세스 토큰도 이 시계로 만료되므로(1시간) 시계를 그만큼 움직인 뒤에는 {@link #refreshed(TestUser)}로 갱신한 사용자로 부른다</li>
 * <li>겹침: 같은 토큰 요청이 모두 토큰을 읽은 뒤 겹치는 장면은 {@link UserTokenQueue}가 서버의 사용자 잠금 앞에 세워 만든다</li>
 * </ul>
 * DB는 테스트끼리 함께 쓰고 지우지 않는다. 테스트마다 새 사용자({@link #signUp()})를 만들어 서로 겹치지 않게 한다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import({TestcontainersConfiguration.class, AcceptanceTest.ServerClock.class})
public abstract class AcceptanceTest {

    @LocalServerPort
    private int port;

    private RestTestClient anonymous;

    @DynamicPropertySource
    static void fakeProviders(DynamicPropertyRegistry registry) {
        FakeProviders.shared().serverProperties().forEach((key, value) -> registry.add(key, () -> value));
    }

    /** 사진 저장소: 실제 S3 호환 저장소({@link PhotoStorageContainer})에 서버를 잇는다 */
    @DynamicPropertySource
    static void photoStorage(DynamicPropertyRegistry registry) {
        PhotoStorageContainer.serverProperties().forEach((key, value) -> registry.add(key, () -> value));
    }

    /**
     * 오늘의 복습 예약 작업({@code ReminderTicker})이 테스트 중에 저절로 돌지 않게 끈다. 테스트는 {@link ReminderTicks}로 직접 부른다.
     */
    @DynamicPropertySource
    static void reminderTickOff(DynamicPropertyRegistry registry) {
        registry.add("chaekmeokja.reminder.tick-enabled", () -> "false");
    }

    /**
     * 계정 완전 삭제 예약 작업({@code AccountPurgeSchedule})이 테스트 중에 저절로 돌지 않게 끈다
     * ( 머리말). 있던 테스트가 지운 계정의 행이 사라지지 않게 하고,
     * 테스트는 {@link AccountPurges}로 직접 부른다.
     */
    @DynamicPropertySource
    static void accountPurgeOff(DynamicPropertyRegistry registry) {
        registry.add("chaekmeokja.account-purge.enabled", () -> "false");
    }

    /**
     * 애플 푸시: 실제 APNs에 갈 수 없어 {@link FakeApns}(HTTP 서버)로 주소와 키를 돌린다. 모든 컨텍스트가 같은 가짜를 쓴다.
     */
    @DynamicPropertySource
    static void fakeApns(DynamicPropertyRegistry registry) {
        FakeApns.shared().serverProperties().forEach((key, value) -> registry.add(key, () -> value));
    }

    /**
     * 카카오 책 검색: 실제 카카오에 갈 수 없어 {@link FakeKakaoBooks}(HTTP 서버)로 주소와 가짜 키를 돌린다. 모든 컨텍스트가 같은 가짜를
     * 써서 컨텍스트가 늘지 않는다. 개발자 환경의 실제 키({@code KAKAO_REST_API_KEY})도 끼지 않는다.
     */
    @DynamicPropertySource
    static void fakeKakaoBooks(DynamicPropertyRegistry registry) {
        FakeKakaoBooks.shared().serverProperties().forEach((key, value) -> registry.add(key, () -> value));
    }

    /** 가짜 카카오의 답과 기록을 테스트마다 지운다 */
    @BeforeEach
    void resetFakeKakaoBooks() {
        FakeKakaoBooks.shared().reset();
    }

    /** 가짜 APNs의 응답 모드와 기록을 테스트마다 지운다 */
    @BeforeEach
    void resetFakeApns() {
        FakeApns.shared().reset();
    }

    @BeforeEach
    void setUpClient() {
        TestClock.shared().reset();
        FakeProviders.shared().reset();
        anonymous = RestTestClient.bindToServer().baseUrl(baseUrl()).build();
    }

    /** 인증 없이 부르는 클라이언트 */
    protected final RestTestClient api() {
        return anonymous;
    }

    /** {@code Authorization: Bearer <accessToken>}을 붙여 부르는 클라이언트 */
    protected final RestTestClient api(String accessToken) {
        return RestTestClient.bindToServer()
                .baseUrl(baseUrl())
                .defaultHeader("Authorization", "Bearer " + accessToken)
                .build();
    }

    /** 경로를 고치거나 인코딩하지 않은 그대로의 주소. 이상한 경로({@code //}, {@code %2F})를 보내는 테스트용 */
    protected final URI rawUri(String path) {
        return URI.create(baseUrl() + path);
    }

    protected final FakeProviders providers() {
        return FakeProviders.shared();
    }

    /** 가짜 APNs. 판정은 그 테스트가 만든 기기 토큰({@link FakeApns#newToken()})으로 걸러서 한다 */
    protected final FakeApns apns() {
        return FakeApns.shared();
    }

    protected final TestClock clock() {
        return TestClock.shared();
    }

    /** {@code POST /auth/{provider}/login}을 이 본문으로 부른다 */
    protected final RestTestClient.ResponseSpec login(String provider, Map<String, Object> body) {
        return api().post()
                .uri("/auth/{provider}/login", provider)
                .contentType(MediaType.APPLICATION_JSON)
                .body(body)
                .exchange();
    }

    /** 공급자 SDK가 방금 준 정상 토큰으로 로그인한다 */
    protected final RestTestClient.ResponseSpec login(ProviderUser user) {
        return login(user.provider(), providers().loginBody(user));
    }

    /** 애플(이메일 있음)로 처음 가입한 사용자. 다른 기능의 인수 테스트가 "로그인한 사용자"로 쓴다 */
    protected final TestUser signUp() {
        return signUp(providers().newUser("apple"));
    }

    /** 이 공급자 사용자로 로그인해(처음이면 가입) 토큰을 받은 사용자 */
    protected final TestUser signUp(ProviderUser identity) {
        JsonNode body = ApiAssertions.expectJson(login(identity), 200);
        String accessToken = body.get("accessToken").asString();
        return new TestUser(
                body.get("user").get("id").asString(),
                accessToken,
                body.get("refreshToken").asString(),
                identity,
                api(accessToken));
    }

    /**
     * {@code POST /auth/refresh}로 새 토큰을 받은 같은 사용자. 액세스 토큰 만료 검사도 {@link TestClock}을 쓰므로
     * 시계를 1시간 이상 움직인 테스트(세션 끝·자동 종료 등)는 요청 전에 이것으로 갈아 끼운다(P-AUTH-01, 액세스 1시간·리프레시 30일).
     * 리프레시 토큰은 회전하므로 돌려받은 새 리프레시 토큰을 넣는다. 예전 TestUser의 리프레시 토큰은 다시 쓰지 않는다
     * (쓴 토큰이 다시 오면 탈취로 보고 그 계정의 토큰을 모두 끊는다).
     */
    protected final TestUser refreshed(TestUser user) {
        JsonNode body = ApiAssertions.expectJson(
                api().post()
                        .uri("/auth/refresh")
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(Map.of("refreshToken", user.refreshToken()))
                        .exchange(),
                200);
        String accessToken = body.get("accessToken").asString();
        return new TestUser(
                user.id(), accessToken, body.get("refreshToken").asString(), user.identity(), api(accessToken));
    }

    private String baseUrl() {
        return "http://localhost:" + port + "/v1";
    }

    /** 서버가 현재 시각을 얻는 {@link Clock}을 {@link TestClock}으로 바꾼다 */
    @TestConfiguration(proxyBeanMethods = false)
    static class ServerClock {

        @Bean
        @Primary
        Clock testClock() {
            return TestClock.shared();
        }
    }
}
