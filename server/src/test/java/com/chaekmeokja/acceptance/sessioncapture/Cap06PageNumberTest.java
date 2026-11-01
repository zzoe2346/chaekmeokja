package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;

import java.util.HashMap;
import java.util.List;
import java.util.Map;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

/**
 * CAP-06 쪽수는 선택이고 1~9999. 등록 때 {@code pageNumber}로 보내거나, 나중에 {@code PATCH /photos/{photoId}}로 넣고 고치며
 * {@code null}이면 지운다(docs/dev/api/session-capture.md). 바뀐 쪽수는 이 API 묶음에 사진을 읽는 엔드포인트가 없어서 여기서는
 * 상태 코드만 본다. 쪽수가 사진 카드와 문장에 보이는지는 review·highlights 인수 테스트 몫이다(검토표 해석 11).
 */
class Cap06PageNumberTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 등록 때 pageNumber 1, 9999면 → 둘 다 201")
	void registerWithPageNumberBounds() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> first = Capture.photo(1);
		first.put("pageNumber", 1);
		Map<String, Object> last = Capture.photo(2);
		last.put("pageNumber", 9999);

		expectJson(Capture.register(user, sessionId, first), 201);
		expectJson(Capture.register(user, sessionId, last), 201);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 등록 때 pageNumber 0, 10000이면 → 각각 422 VALIDATION_FAILED")
	void registerWithPageNumberOutOfRange() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));

		for (int pageNumber : List.of(0, 10000)) {
			Map<String, Object> body = Capture.photo(1);
			body.put("pageNumber", pageNumber);
			expectError(Capture.register(user, sessionId, body), 422, "VALIDATION_FAILED");
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 등록한 사진에 쪽수 158을 넣고, 1, 9999로 고치면 → 모두 200")
	void patchPageNumber() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String photoId = Sessions.registerPhoto(user, sessionId, 1);

		for (int pageNumber : List.of(158, 1, 9999)) {
			Capture.patchPhoto(user, photoId, Map.of("pageNumber", pageNumber)).expectStatus().isOk();
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 쪽수를 null로 보내면 → 200(쪽수를 지운다)")
	void clearPageNumber() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		Map<String, Object> withPage = Capture.photo(1);
		withPage.put("pageNumber", 158);
		String photoId = expectJson(Capture.register(user, sessionId, withPage), 201).get("photoId").asString();
		Map<String, Object> clear = new HashMap<>();
		clear.put("pageNumber", null);

		Capture.patchPhoto(user, photoId, clear).expectStatus().isOk();
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 쪽수를 0, 10000으로 고치면 → 각각 422 VALIDATION_FAILED")
	void patchPageNumberOutOfRange() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String photoId = Sessions.registerPhoto(user, sessionId, 1);

		for (int pageNumber : List.of(0, 10000)) {
			Map<String, Object> body = Map.of("pageNumber", pageNumber);
			expectError(Capture.patchPhoto(user, photoId, body), 422, "VALIDATION_FAILED");
		}
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 없는 사진의 쪽수를 고치면 → 404 NOT_FOUND")
	void unknownPhoto() {
		TestUser user = signUp();
		String unknown = "ph_doesnotexist";
		Map<String, Object> body = Map.of("pageNumber", 158);

		expectError(Capture.patchPhoto(user, unknown, body), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 다른 사용자의 사진 쪽수를 고치면 → 404 NOT_FOUND")
	void otherUsersPhotoIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String sessionId = Sessions.start(owner, Books.add(owner, "책", null));
		String photoId = Sessions.registerPhoto(owner, sessionId, 1);
		Map<String, Object> body = Map.of("pageNumber", 158);

		expectHiddenFromOtherUser(stranger, c -> c.patch()
			.uri("/photos/{photoId}", photoId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-06 로그인하지 않고 쪽수를 고치면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String photoId = Sessions.registerPhoto(user, sessionId, 1);
		Map<String, Object> body = Map.of("pageNumber", 158);

		expectLoginRequired(api(), c -> c.patch()
			.uri("/photos/{photoId}", photoId)
			.contentType(MediaType.APPLICATION_JSON)
			.body(body)
			.exchange());
	}

}
