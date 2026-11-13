package com.chaekmeokja.acceptance.actionsuggest;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;

import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;

import org.springframework.http.MediaType;
import tools.jackson.databind.JsonNode;

/**
 * 해보기 스위치 테스트의 API 준비(docs/work/2026-11-13-action-cost-guard/spec.md "Verify"). {@link SuggestSetup}의 사진 준비는
 * private이고 완료 응답을 돌려주지 않는 도우미가 있어, 필요한 것만 같은 방식으로 따로 둔다.
 */
final class SwitchSetup {

	private SwitchSetup() {
	}

	/**
	 * 표준 사진({@link WorkerResults#standardPhoto})을 건너뛰기로 임시 저장해 남긴 문장 0개로 되짚어 보기를 마치고, 완료 응답 본문(200)을
	 * 돌려준다.
	 */
	static Completion completeWithNothingKept(TestUser user, WorkerResults worker, String bookTitle) {
		String sessionId = SuggestSetup.startSession(user, bookTitle);
		Map<String, Object> photo = new LinkedHashMap<>();
		photo.put("shotOrder", 1);
		photo.put("pageNumber", SuggestSetup.PAGE);
		photo.put("contentType", "image/jpeg");
		photo.put("byteSize", 812345);
		photo.put("blurScore", 0.82);
		photo.put("replacesPhotoId", null);
		photo.put("clientOcr", null);
		String photoId = expectJson(user.api().post().uri("/sessions/{sessionId}/photos", sessionId)
			.header("Idempotency-Key", UUID.randomUUID().toString()).contentType(MediaType.APPLICATION_JSON)
			.body(photo).exchange(), 201).get("photoId").asString();
		expectJson(user.api().post().uri("/sessions/{sessionId}/end", sessionId)
			.contentType(MediaType.APPLICATION_JSON).body(Map.of()).exchange(), 200);
		worker.standardPhoto(photoId);
		Map<String, Object> draft = new LinkedHashMap<>();
		draft.put("selections", List.of());
		draft.put("manualTexts", List.of());
		draft.put("skipped", true);
		expectJson(user.api().put().uri("/sessions/{sessionId}/review/photos/{photoId}", sessionId, photoId)
			.contentType(MediaType.APPLICATION_JSON).body(draft).exchange(), 200);
		return new Completion(sessionId, SuggestSetup.complete(user, sessionId));
	}

	/** 완료한 세션과 그 완료 응답 본문 */
	record Completion(String sessionId, JsonNode body) {
	}

	/** {@code GET /sessions/{id}}의 {@code status} */
	static String sessionStatus(TestUser user, String sessionId) {
		return expectJson(user.api().get().uri("/sessions/{sessionId}", sessionId).exchange(), 200).get("status")
			.asString();
	}

	/** 응답 본문의 필드 이름들 */
	static List<String> fieldNames(JsonNode body) {
		return body.properties().stream().map(Map.Entry::getKey).toList();
	}

}
