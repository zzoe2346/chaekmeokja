package com.chaekmeokja.review.api;

import com.chaekmeokja.review.application.CompleteView;
import com.chaekmeokja.review.application.DraftView;
import com.chaekmeokja.review.application.RecommendationView;
import com.chaekmeokja.review.application.ReviewService;
import com.chaekmeokja.review.application.ReviewView;
import com.chaekmeokja.review.application.SentencesView;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.Principal;
import java.util.HexFormat;
import java.util.Map;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestHeader;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.context.request.WebRequest;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * 되짚어 보기. 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의
 * sub(us_…)다.
 */
@RestController
class ReviewController {

    private final ReviewService reviewService;

    private final JsonMapper json;

    ReviewController(ReviewService reviewService, JsonMapper json) {
        this.reviewService = reviewService;
        this.json = json;
    }

    /** REV-01. 200 + 사진별 표시 묶음·추천·임시 저장. {@code ETag}가 {@code If-None-Match}와 같으면 304, 본문 없음 */
    @GetMapping("/sessions/{sessionId}/review")
    ResponseEntity<ReviewView> review(Principal principal, @PathVariable String sessionId, WebRequest request) {
        ReviewView view = reviewService.get(principal.getName(), sessionId);
        String etag = etag(json.writeValueAsBytes(view));
        if (request.checkNotModified(etag)) {
            return null;
        }
        return ResponseEntity.ok().eTag(etag).body(view);
    }

    /**
     * AI 추천 받기. 200 + 지금 추천 상태({@code pending}, 이미 끝났으면 {@code done}). 여러 번 불러도 작업은 하나다. 결과는 조회의
     * {@code recommended}로 온다({@code pollAfterMs}로 다시 부른다)
     */
    @PostMapping("/sessions/{sessionId}/review/photos/{photoId}/recommendation")
    RecommendationView requestRecommendation(
            Principal principal, @PathVariable String sessionId, @PathVariable String photoId) {
        return reviewService.requestRecommendation(principal.getName(), sessionId, photoId);
    }

    /** REV-04·05·10·13. 200 + 저장한 선택 */
    @PutMapping("/sessions/{sessionId}/review/photos/{photoId}")
    Map<String, DraftView> saveDraft(
            Principal principal,
            @PathVariable String sessionId,
            @PathVariable String photoId,
            @RequestBody(required = false) JsonNode body) {
        return Map.of("draft", reviewService.saveDraft(principal.getName(), sessionId, photoId, body));
    }

    /** REV-12. 200 + 확정한 문장 수·ID와 다음 화면 */
    @PostMapping("/sessions/{sessionId}/review/complete")
    CompleteView complete(
            Principal principal,
            @PathVariable String sessionId,
            @RequestHeader(name = "Idempotency-Key", required = false) String idempotencyKey) {
        return reviewService.complete(principal.getName(), sessionId, idempotencyKey);
    }

    /** REV-14. 200 + 페이지 문장 전체 */
    @GetMapping("/photos/{photoId}/sentences")
    SentencesView sentences(Principal principal, @PathVariable String photoId) {
        return reviewService.sentences(principal.getName(), photoId);
    }

    /** 응답 본문의 해시(강한 ETag) */
    private static String etag(byte[] body) {
        try {
            return "\""
                    + HexFormat.of()
                            .formatHex(MessageDigest.getInstance("SHA-256").digest(body)) + "\"";
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException(e);
        }
    }
}
