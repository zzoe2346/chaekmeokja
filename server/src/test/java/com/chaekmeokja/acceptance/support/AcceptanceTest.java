package com.chaekmeokja.acceptance.support;

import java.net.URI;

import com.chaekmeokja.TestcontainersConfiguration;

import org.junit.jupiter.api.BeforeEach;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.context.annotation.Import;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 인수 테스트의 바탕. 실제 포트로 서버를 띄우고(Testcontainers DB), HTTP 요청만으로 확인한다.
 * <p>
 * 인수 테스트는 이 패키지(acceptance.support) 밖의 서버 클래스를 import하지 않는다(ArchitectureRulesTest).
 * API로 만들 수 없는 사전 상태(자동 종료, 워커 결과)가 필요하면 이 패키지에 도우미를 두고 이유를 주석에 적는다.
 * <p>
 * 경로는 API 문서 그대로 쓴다: {@code api().get().uri("/app-config")}는 {@code /v1/app-config}로 간다.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
@Import(TestcontainersConfiguration.class)
public abstract class AcceptanceTest {

	@LocalServerPort
	private int port;

	private RestTestClient anonymous;

	@BeforeEach
	void setUpClient() {
		anonymous = RestTestClient.bindToServer().baseUrl("http://localhost:" + port + "/v1").build();
	}

	/** 인증 없이 부르는 클라이언트. 로그인한 테스트 사용자 클라이언트는 auth 기능 작업 때 더한다. */
	protected RestTestClient api() {
		return anonymous;
	}

	/** 경로를 고치거나 인코딩하지 않은 그대로의 주소. 이상한 경로({@code //}, {@code %2F})를 보내는 테스트용 */
	protected URI rawUri(String path) {
		return URI.create("http://localhost:" + port + "/v1" + path);
	}

}
