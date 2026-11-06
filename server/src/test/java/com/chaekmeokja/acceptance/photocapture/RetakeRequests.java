package com.chaekmeokja.acceptance.photocapture;

import java.util.Map;

/**
 * 다시 찍기(REV-08) 등록 본문(docs/work/2026-11-05-photo-capture/spec.md "POST /sessions/{sessionId}/photos"의
 * {@code replacesPhotoId}). 같은 {@code POST /sessions/{sessionId}/photos}를 새 {@code Idempotency-Key}로 보낸다.
 */
final class RetakeRequests {

	private RetakeRequests() {
	}

	/** {@link PhotoRequests#body}에 {@code replacesPhotoId}만 채운 본문. 요청의 {@code shotOrder}는 서버가 쓰지 않는다 */
	static Map<String, Object> body(int shotOrder, long byteSize, String replacesPhotoId) {
		Map<String, Object> body = PhotoRequests.body(shotOrder, byteSize);
		body.put("replacesPhotoId", replacesPhotoId);
		return body;
	}

}
