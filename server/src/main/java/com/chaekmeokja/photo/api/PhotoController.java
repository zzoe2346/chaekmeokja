package com.chaekmeokja.photo.api;

import com.chaekmeokja.photo.application.PhotoImage;
import com.chaekmeokja.photo.application.PhotoService;
import com.chaekmeokja.photo.application.RegisterPhoto;
import com.chaekmeokja.photo.application.RegisteredPhoto;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;

/**
 * 사진. 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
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

    /** REV-07. 200 + 원본을 받을 서명 주소 */
    @GetMapping("/photos/{photoId}/image")
    PhotoImage image(Principal principal, @PathVariable String photoId) {
        return photoService.image(principal.getName(), photoId);
    }

    /** CAP-06. 200 + 사진 한 장. 본문의 {@code pageNumber}가 없으면 그대로, {@code null}이면 지운다 */
    @PatchMapping("/photos/{photoId}")
    PhotoResponse changePageNumber(
            Principal principal, @PathVariable String photoId, @RequestBody(required = false) JsonNode body) {
        return PhotoResponse.from(photoService.changePageNumber(principal.getName(), photoId, body));
    }

    /** CAP-01. 처음이면 201, 같은 키로 다시 오면 200 + 새 업로드 주소 */
    @PostMapping("/sessions/{sessionId}/photos")
    ResponseEntity<RegisterPhotoResponse> register(
            Principal principal,
            @PathVariable String sessionId,
            @RequestHeader(name = "Idempotency-Key", required = false) String idempotencyKey,
            @RequestBody RegisterPhoto request) {
        RegisteredPhoto registered = photoService.register(principal.getName(), sessionId, idempotencyKey, request);
        return ResponseEntity.status(registered.created() ? HttpStatus.CREATED : HttpStatus.OK)
                .body(RegisterPhotoResponse.from(registered));
    }
}
