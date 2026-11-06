package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import javax.sql.DataSource;

import com.chaekmeokja.acceptance.actionsuggest.SuggestSetup.Completed;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;

/**
 * API 키 없이 띄운 서버(docs/work/2026-11-05-action-suggest/spec.md "설정"의 {@code chaekmeokja.llm.api-key}, Decisions "키 없는 로컬").
 * 가짜 LLM 없이 실제 LLM 구현을 쓴다. 키를 빈 값으로 두는 것이 이 테스트의 입력이라 여기서 정한다(개발자 환경 변수의 키가 끼지 않게).
 */
class Act04NoApiKeyTest extends AcceptanceTest {

	@DynamicPropertySource
	static void noApiKey(DynamicPropertyRegistry registry) {
		registry.add("chaekmeokja.llm.api-key", () -> "");
		// 컨텍스트가 하나 더 뜬다. 테스트 DB 연결 수가 모자라지 않게 풀을 작게
		registry.add("spring.datasource.hikari.maximum-pool-size", () -> "2");
	}

	@Autowired
	private DataSource dataSource;

	@Test
	@DisplayName("ACT-04 V58 API 키가 빈 설정으로 띄움 → 서버가 뜨고 제안 받기 → 503 ACTION_UNAVAILABLE")
	void emptyApiKeyIsUnavailable() {
		// 서버가 떴다: 로그인과 다른 기능이 된다
		expectJson(api().get().uri("/app-config").exchange(), 200);
		TestUser user = signUp();
		Completed s = SuggestSetup.standard(user, new WorkerResults(dataSource), "키 없이 읽은 책");

		expectError(SuggestRequests.suggest(user, s.sessionId()), 503, "ACTION_UNAVAILABLE");
		assertThat(new ActionRows(dataSource).items(s.sessionId())).isEmpty();
		assertThat(new ActionRows(dataSource).statusOrNone(s.sessionId())).isEqualTo("none");
	}

}
