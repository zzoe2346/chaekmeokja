package com.chaekmeokja.acceptance.support;

import java.net.URI;
import java.time.Clock;
import java.util.Map;

import com.chaekmeokja.TestcontainersConfiguration;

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
 * <li>시간: 토큰 만료처럼 시간이 지나야 보이는 규칙은 {@link TestClock}을 서버 시계로 끼워 움직인다. 테스트마다 처음 시각으로 돌아간다</li>
 * <li>사진 저장소: 앱이 presigned URL로 올리는 객체 저장소는 {@link PhotoStorage}(SeaweedFS 컨테이너)로 돌린다</li>
 * <li>스케줄러: 자동 종료처럼 서버가 뒤에서 하는 일은 주기를 줄여 띄우고 {@link Eventually}로 기다린다</li>
 * </ul>
 * DB는 테스트끼리 함께 쓰고 지우지 않는다. 테스트마다 새 사용자({@link #signUp()})를 만들어 서로 겹치지 않게 한다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import({ TestcontainersConfiguration.class, AcceptanceTest.ServerClock.class })
public abstract class AcceptanceTest {

	@LocalServerPort
	private int port;

	private RestTestClient anonymous;

	@DynamicPropertySource
	static void fakeProviders(DynamicPropertyRegistry registry) {
		FakeProviders.shared().serverProperties().forEach((key, value) -> registry.add(key, () -> value));
	}

	/**
	 * 사진 저장소(SeaweedFS 컨테이너, 서버가 읽을 때 뜬다)와 자동 종료 스케줄러 주기. 자동 종료는 시계를 움직인 뒤
	 * 스케줄러가 돌아야 보여서, 주기를 짧게 줄이고 {@link Eventually}로 기다린다.
	 */
	@DynamicPropertySource
	static void photoStorageAndScheduler(DynamicPropertyRegistry registry) {
		PhotoStorage.register(registry);
		registry.add("chaekmeokja.sessions.auto-end-interval", Eventually.SCHEDULER_INTERVAL::toString);
	}

	@BeforeEach
	void setUpClient() {
		TestClock.shared().reset();
		anonymous = RestTestClient.bindToServer().baseUrl(baseUrl()).build();
	}

	/** 인증 없이 부르는 클라이언트 */
	protected RestTestClient api() {
		return anonymous;
	}

	/** {@code Authorization: Bearer <accessToken>}을 붙여 부르는 클라이언트 */
	protected RestTestClient api(String accessToken) {
		return RestTestClient.bindToServer()
			.baseUrl(baseUrl())
			.defaultHeader("Authorization", "Bearer " + accessToken)
			.build();
	}

	/** 경로를 고치거나 인코딩하지 않은 그대로의 주소. 이상한 경로({@code //}, {@code %2F})를 보내는 테스트용 */
	protected URI rawUri(String path) {
		return URI.create(baseUrl() + path);
	}

	protected FakeProviders providers() {
		return FakeProviders.shared();
	}

	protected TestClock clock() {
		return TestClock.shared();
	}

	/** {@code POST /auth/{provider}/login}을 이 본문으로 부른다 */
	protected RestTestClient.ResponseSpec login(String provider, Map<String, Object> body) {
		return api().post()
			.uri("/auth/{provider}/login", provider)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange();
	}

	/** 공급자 SDK가 방금 준 정상 토큰으로 로그인한다 */
	protected RestTestClient.ResponseSpec login(ProviderUser user) {
		return login(user.provider(), providers().loginBody(user));
	}

	/** 카카오(이메일 있음)로 처음 가입한 사용자. 다른 기능의 인수 테스트가 "로그인한 사용자"로 쓴다 */
	protected TestUser signUp() {
		return signUp(providers().newUser("kakao"));
	}

	/** 이 공급자 사용자로 로그인해(처음이면 가입) 토큰을 받은 사용자 */
	protected TestUser signUp(ProviderUser identity) {
		JsonNode body = ApiAssertions.expectJson(login(identity), 200);
		String accessToken = body.get("accessToken").asString();
		return new TestUser(body.get("user").get("id").asString(), accessToken, body.get("refreshToken").asString(),
				identity, api(accessToken));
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
