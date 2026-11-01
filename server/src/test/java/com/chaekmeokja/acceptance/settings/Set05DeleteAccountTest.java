package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ProviderUser;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpMethod;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;
import tools.jackson.databind.JsonNode;

/**
 * SET-05 계정 삭제와 P-DATA-01 "요청 즉시 접근 차단". {@code DELETE /me}(docs/dev/api/settings.md, 결정 D01·D02).
 * 사진·문장·해보기의 완전 삭제(7일 안, 뒤에서)는 HTTP로 볼 수 없어 검토표 "해석"에 남긴다.
 */
class Set05DeleteAccountTest extends AcceptanceTest {

	private static final Map<String, Object> CONFIRM = Map.of("confirm", "DELETE");

	@Tag("pending")
	@Test
	@DisplayName("P-DATA-01 confirm DELETE로 계정을 지우면 → 202, 그 액세스 토큰은 401 UNAUTHORIZED, 리프레시 토큰은 401 REFRESH_TOKEN_INVALID")
	void deleteBlocksAccessImmediately() {
		TestUser user = signUp();

		deleteMe(user, CONFIRM).expectStatus().isAccepted();

		expectError(user.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
		expectError(refresh(user.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("P-DATA-01 다른 기기에서도 로그인해 둔 계정을 지우면 → 다른 기기의 액세스·리프레시 토큰도 바로 401")
	void deleteBlocksOtherDevices() {
		TestUser phone = signUp();
		TestUser tablet = signUp(phone.identity());

		deleteMe(phone, CONFIRM).expectStatus().isAccepted();

		expectError(tablet.api().get().uri("/me").exchange(), 401, "UNAUTHORIZED");
		expectError(refresh(tablet.refreshToken()), 401, "REFRESH_TOKEN_INVALID");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 지운 뒤 같은 공급자로 다시 로그인하면 → 200 새 계정(isNewUser true, 다른 id), 설정·동의 기록은 처음 상태")
	void sameProviderAfterDeleteIsNewAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser before = signUp(kakao);
		before.api()
			.patch()
			.uri("/me/settings")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("reviewEnabled", true, "hidePreview", true))
			.exchange()
			.expectStatus()
			.isOk();
		before.api()
			.post()
			.uri("/me/agreements")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("ageConfirmed", true, "termsVersion", "2026-10-01", "privacyVersion", "2026-10-01"))
			.exchange()
			.expectStatus()
			.isOk();
		deleteMe(before, CONFIRM).expectStatus().isAccepted();

		JsonNode login = expectJson(login(kakao), 200);

		assertThat(login.get("isNewUser").asBoolean()).isTrue();
		String newId = login.get("user").get("id").asString();
		assertThat(newId).isNotEqualTo(before.id());
		JsonNode me = expectJson(api(login.get("accessToken").asString()).get().uri("/me").exchange(), 200);
		assertThat(me.get("settings").get("reviewEnabled").asBoolean()).isFalse();
		assertThat(me.get("settings").get("hidePreview").asBoolean()).isFalse();
		assertThat(me.get("agreements").isNull()).isTrue();
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 지운 계정의 이메일로 다른 공급자 로그인이 오면 → 연결을 묻지 않고(ACCOUNT_EXISTS 아님) 200 새 계정")
	void sameEmailOtherProviderAfterDeleteIsNewAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser before = signUp(kakao);
		deleteMe(before, CONFIRM).expectStatus().isAccepted();

		JsonNode login = expectJson(login(providers().newUser("google", kakao.email())), 200);

		assertThat(login.get("isNewUser").asBoolean()).isTrue();
		assertThat(login.get("user").get("id").asString()).isNotEqualTo(before.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 구글을 연결한 계정을 지우면 → 연결했던 구글로 로그인해도 200 새 계정")
	void linkedProviderAfterDeleteIsNewAccount() {
		ProviderUser kakao = providers().newUser("kakao");
		TestUser before = signUp(kakao);
		ProviderUser google = providers().newUser("google", kakao.email());
		JsonNode exists = expectError(login(google), 409, "ACCOUNT_EXISTS");
		expectJson(api().post()
			.uri("/auth/link")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("linkToken", exists.get("details").get("linkToken").asString(), "existingProviderToken",
					providers().providerToken(kakao)))
			.exchange(), 200);
		deleteMe(before, CONFIRM).expectStatus().isAccepted();

		JsonNode login = expectJson(login(google), 200);

		assertThat(login.get("isNewUser").asBoolean()).isTrue();
		assertThat(login.get("user").get("id").asString()).isNotEqualTo(before.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 애플로 가입한 계정을 지우면 → 로그인 때 받은 애플 리프레시 토큰으로 애플 토큰 해지 API를 부른다(D01)")
	void appleTokenIsRevoked() {
		ProviderUser apple = providers().newUser("apple");
		TestUser user = signUp(apple);

		deleteMe(user, CONFIRM).expectStatus().isAccepted();

		assertThat(providers().revokedAppleUsers()).containsOnlyOnce(apple);
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 confirm이 없거나 DELETE가 아니면(delete) → 422 VALIDATION_FAILED, 계정은 그대로 쓸 수 있다")
	void confirmRequired() {
		TestUser user = signUp();
		Map<String, Object> lowercase = Map.of("confirm", "delete");

		expectError(deleteMe(user, Map.of()), 422, "VALIDATION_FAILED");
		expectError(deleteMe(user, lowercase), 422, "VALIDATION_FAILED");

		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("id").asString()).isEqualTo(user.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 삭제 사유 code 다섯 가지는 → 각각 202")
	void everyReasonCodeAccepted() {
		for (String code : List.of("not_using", "missing_feature", "privacy", "hard_to_use", "other")) {
			TestUser user = signUp();

			deleteMe(user, Map.of("confirm", "DELETE", "reason", Map.of("code", code))).expectStatus().isAccepted();
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 사유 text가 0자, 200자면 → 각각 202")
	void reasonTextUpTo200Accepted() {
		for (String text : List.of("", "가".repeat(200))) {
			TestUser user = signUp();

			deleteMe(user, Map.of("confirm", "DELETE", "reason", Map.of("code", "other", "text", text))).expectStatus()
				.isAccepted();
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 사유 text가 201자이거나 code가 목록에 없으면(bored) → 422 VALIDATION_FAILED, 계정은 지워지지 않는다")
	void invalidReasonRejected() {
		TestUser user = signUp();
		Map<String, Object> tooLong = Map.of("confirm", "DELETE", "reason", Map.of("code", "other", "text", "가".repeat(201)));
		Map<String, Object> unknownCode = Map.of("confirm", "DELETE", "reason", Map.of("code", "bored"));

		expectError(deleteMe(user, tooLong), 422, "VALIDATION_FAILED");
		expectError(deleteMe(user, unknownCode), 422, "VALIDATION_FAILED");

		assertThat(expectJson(user.api().get().uri("/me").exchange(), 200).get("id").asString()).isEqualTo(user.id());
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-05 DELETE /me를 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void deleteRequiresLogin() {
		expectLoginRequired(api(), c -> c.method(HttpMethod.DELETE)
			.uri("/me")
			.contentType(MediaType.APPLICATION_JSON)
			.body(CONFIRM)
			.exchange());
	}

	private static RestTestClient.ResponseSpec deleteMe(TestUser user, Map<String, Object> body) {
		return user.api().method(HttpMethod.DELETE).uri("/me").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	private RestTestClient.ResponseSpec refresh(String refreshToken) {
		return api().post()
			.uri("/auth/refresh")
			.contentType(MediaType.APPLICATION_JSON)
			.body(Map.of("refreshToken", refreshToken))
			.exchange();
	}

}
