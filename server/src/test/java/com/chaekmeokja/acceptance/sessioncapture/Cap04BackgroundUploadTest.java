package com.chaekmeokja.acceptance.sessioncapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectHiddenFromOtherUser;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;
import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.time.Instant;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.Books;
import com.chaekmeokja.acceptance.support.PhotoStorage;
import com.chaekmeokja.acceptance.support.Sessions;
import com.chaekmeokja.acceptance.support.TestUser;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import tools.jackson.databind.JsonNode;

/**
 * CAP-04 사진은 뒤에서 올라간다. 앱은 등록 응답의 {@code uploadUrl}로 저장소에 직접 PUT하고 {@code POST /photos/{id}/uploaded}로
 * 알린다. 서버는 저장소에 파일이 있는지 보고({@code 409 UPLOAD_NOT_FOUND}) 분석 작업을 등록해 202 + {@code status: queued}를
 * 준다(docs/dev/api/session-capture.md). 백그라운드로 올리는 것은 앱이 한다.
 * <p>
 * 저장소는 실제 S3 호환 저장소({@link PhotoStorage}, SeaweedFS)다. 저장소가 서명 시각을 실제 시각으로 검사하므로 파일을 올리는
 * 테스트는 먼저 서버 시계를 실제 시각에 맞춘다. 작업 큐 안(누가 언제 가져가는지)은 보지 않는다. 인수 테스트에는 워커가 없어서
 * 등록된 작업이 {@code queued}에 머문다(검토표 "ADR 0011·0012 채택 뒤 확정").
 */
class Cap04BackgroundUploadTest extends AcceptanceTest {

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 등록 응답의 uploadUrl·uploadHeaders로 저장소에 PUT하면 → 저장소가 받는다(200)")
	void uploadUrlAcceptsPhoto() {
		PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));

		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);

		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 올린 뒤 업로드 완료를 알리면 → 202, photoId 그대로, status queued")
	void uploadedQueuesAnalysis() {
		PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
		String photoId = registration.get("photoId").asString();

		JsonNode queued = expectJson(Capture.uploaded(user, photoId), 202);

		assertThat(queued.get("photoId").asString()).isEqualTo(photoId);
		assertThat(queued.get("status").asString()).isEqualTo("queued");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 업로드 완료를 두 번 알리면 → 두 번째도 202, 현재 상태 queued 그대로")
	void uploadedTwiceReturnsCurrentState() {
		PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
		String photoId = registration.get("photoId").asString();
		expectJson(Capture.uploaded(user, photoId), 202);

		JsonNode again = expectJson(Capture.uploaded(user, photoId), 202);

		assertThat(again.get("photoId").asString()).isEqualTo(photoId);
		assertThat(again.get("status").asString()).isEqualTo("queued");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 파일을 올리지 않고 업로드 완료를 알리면 → 409 UPLOAD_NOT_FOUND, 올린 뒤 다시 알리면 202")
	void uploadedWithoutFileIsRejected() {
		PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		String photoId = registration.get("photoId").asString();

		expectError(Capture.uploaded(user, photoId), 409, "UPLOAD_NOT_FOUND");

		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
		expectJson(Capture.uploaded(user, photoId), 202);
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 시작 5분 뒤 업로드 완료를 알리면 → 세션 lastActivityAt이 그 시각, startedAt은 그대로, status open")
	void uploadedUpdatesLastActivity() {
		Instant startedAt = PhotoStorage.useStorageTime();
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		JsonNode registration = expectJson(Capture.register(user, sessionId, Capture.photo(1)), 201);
		assertThat(PhotoStorage.upload(registration, PhotoStorage.fakeJpeg(Capture.BYTE_SIZE))).isEqualTo(200);
		clock().advance(Duration.ofMinutes(5));

		expectJson(Capture.uploaded(user, registration.get("photoId").asString()), 202);

		JsonNode session = Sessions.get(user, sessionId);
		assertThat(Instant.parse(session.get("lastActivityAt").asString()))
			.isEqualTo(startedAt.plus(Duration.ofMinutes(5)));
		assertThat(Instant.parse(session.get("startedAt").asString())).isEqualTo(startedAt);
		assertThat(session.get("status").asString()).isEqualTo("open");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 없는 사진의 업로드 완료를 알리면 → 404 NOT_FOUND")
	void unknownPhoto() {
		TestUser user = signUp();
		String unknown = "ph_doesnotexist";

		expectError(Capture.uploaded(user, unknown), 404, "NOT_FOUND");
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 다른 사용자의 사진에 업로드 완료를 알리면 → 404 NOT_FOUND")
	void otherUsersPhotoIsHidden() {
		TestUser owner = signUp();
		TestUser stranger = signUp();
		String sessionId = Sessions.start(owner, Books.add(owner, "책", null));
		String photoId = Sessions.registerPhoto(owner, sessionId, 1);

		expectHiddenFromOtherUser(stranger, c -> c.post().uri("/photos/{photoId}/uploaded", photoId).exchange());
	}

	@Tag("pending")
	@Test
	@DisplayName("CAP-04 로그인하지 않고 업로드 완료를 알리면 → 401 UNAUTHORIZED")
	void loginRequired() {
		TestUser user = signUp();
		String sessionId = Sessions.start(user, Books.add(user, "책", null));
		String photoId = Sessions.registerPhoto(user, sessionId, 1);

		expectLoginRequired(api(), c -> c.post().uri("/photos/{photoId}/uploaded", photoId).exchange());
	}

}
