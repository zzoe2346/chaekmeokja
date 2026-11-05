package com.chaekmeokja.photo.api;

import java.time.Instant;
import java.util.Map;

import com.chaekmeokja.photo.application.RegisteredPhoto;

/** 사진 등록 응답(spec "POST /sessions/{sessionId}/photos") */
record RegisterPhotoResponse(String photoId, String uploadUrl, Map<String, String> uploadHeaders, Instant expiresAt,
		PhotoResponse photo) {

	static RegisterPhotoResponse from(RegisteredPhoto registered) {
		return new RegisterPhotoResponse(registered.photo().photoId(), registered.uploadUrl().toString(),
				registered.uploadHeaders(), registered.expiresAt(), PhotoResponse.from(registered.photo()));
	}

}
