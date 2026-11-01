package com.chaekmeokja.acceptance.settings;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;

import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * SET-04 로그아웃 중 서버가 하는 일: 앱이 로그아웃 전에 부르는 {@code DELETE /me/devices/{deviceId}}
 * (docs/dev/api/settings.md, docs/dev/api/auth.md "logout"). {@code POST /auth/logout} 자체는 AUTH-02 인수 테스트가 본다.
 * 푸시 토큰 등록({@code PUT})의 규칙은 reminder(RVW-01) 인수 테스트 몫이라 여기서는 준비로만 쓴다.
 */
class Set04LogoutDeviceTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("SET-04 등록한 기기를 해제하면 → 204, 같은 기기를 다시 해제하면 → 404 NOT_FOUND")
	void unregisterDevice() {
		TestUser user = signUp();
		String deviceId = registerDevice(user);

		unregister(user, deviceId).expectStatus().isNoContent();

		expectError(unregister(user, deviceId), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-04 등록한 적 없는 기기를 해제하면 → 404 NOT_FOUND")
	void unknownDevice() {
		TestUser user = signUp();

		expectError(unregister(user, UUID.randomUUID().toString()), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-04 다른 사용자의 기기를 해제하면 → 404 NOT_FOUND, 주인의 기기는 남아 주인이 해제하면 204")
	void otherUsersDeviceIsHidden() {
		TestUser owner = signUp();
		String deviceId = registerDevice(owner);

		expectHiddenFromOtherUser(signUp(), c -> c.delete().uri("/me/devices/{deviceId}", deviceId).exchange());

		unregister(owner, deviceId).expectStatus().isNoContent();
	}

	@Tag("pending")
	@Test
	@DisplayName("SET-04 기기 등록·해제를 로그인하지 않고 부르면 → 401 UNAUTHORIZED")
	void devicesRequireLogin() {
		String deviceId = UUID.randomUUID().toString();

		expectLoginRequired(api(), c -> c.delete().uri("/me/devices/{deviceId}", deviceId).exchange());
		expectLoginRequired(api(), c -> c.put()
			.uri("/me/devices/{deviceId}", deviceId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(deviceBody())
			.exchange());
	}

	/** 앱이 처음 설치 때 만든 UUID로 푸시 토큰을 등록한다. 성공 상태(200·204)는 RVW-01이 정하므로 2xx만 본다 */
	private static String registerDevice(TestUser user) {
		String deviceId = UUID.randomUUID().toString();
		user.api()
			.put()
			.uri("/me/devices/{deviceId}", deviceId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(deviceBody())
			.exchange()
			.expectStatus()
			.is2xxSuccessful();
		return deviceId;
	}

	private static Map<String, Object> deviceBody() {
		return Map.of("platform", "ios", "pushToken", UUID.randomUUID().toString().replace("-", ""), "appVersion",
				"1.0.0");
	}

	private static RestTestClient.ResponseSpec unregister(TestUser user, String deviceId) {
		return user.api().delete().uri("/me/devices/{deviceId}", deviceId).exchange();
	}

}
