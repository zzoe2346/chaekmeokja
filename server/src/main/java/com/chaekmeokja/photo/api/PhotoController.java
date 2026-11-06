package com.chaekmeokja.photo.api;

import java.security.Principal;

import com.chaekmeokja.photo.application.PhotoService;
import com.chaekmeokja.photo.application.RegisterPhoto;
import com.chaekmeokja.photo.application.RegisteredPhoto;

import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 사진(docs/work/2026-11-05-photo-capture/spec.md). 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
class PhotoController {

	private final PhotoService photoService;

	PhotoController(PhotoService photoService) {
		this.photoService = photoService;
	}

	/** CAP-04. 202 + 사진 한 장 */
	@PostMapping("/photos/{photoId}/uploaded")
	@ResponseStatus(HttpStatus.ACCEPTED)
	PhotoResponse uploaded(Principal principal, @PathVariable String photoId) {
		return PhotoResponse.from(photoService.markUploaded(principal.getName(), photoId));
	}

	/** CAP-01. 처음이면 201, 같은 키로 다시 오면 200 + 새 업로드 주소 */
	@PostMapping("/sessions/{sessionId}/photos")
	ResponseEntity<RegisterPhotoResponse> register(Principal principal, @PathVariable String sessionId,
			@RequestHeader(name = "Idempotency-Key", required = false) String idempotencyKey,
			@RequestBody RegisterPhoto request) {
		RegisteredPhoto registered = photoService.register(principal.getName(), sessionId, idempotencyKey, request);
		return ResponseEntity.status(registered.created() ? HttpStatus.CREATED : HttpStatus.OK)
			.body(RegisterPhotoResponse.from(registered));
	}

}
