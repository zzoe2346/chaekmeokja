package com.chaekmeokja.review.api;

import java.security.Principal;

import com.chaekmeokja.review.application.ReviewService;
import com.chaekmeokja.review.application.ReviewView;
import com.chaekmeokja.review.application.SentencesView;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/**
 * 되짚어 보기(docs/work/2026-11-05-review-look-back/spec.md). 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의
 * sub(us_…)다.
 */
@RestController
class ReviewController {

	private final ReviewService reviewService;

	ReviewController(ReviewService reviewService) {
		this.reviewService = reviewService;
	}

	/** REV-01. 200 + 사진별 표시 묶음·추천 */
	@GetMapping("/sessions/{sessionId}/review")
	ReviewView review(Principal principal, @PathVariable String sessionId) {
		return reviewService.get(principal.getName(), sessionId);
	}

	/** REV-14. 200 + 페이지 문장 전체 */
	@GetMapping("/photos/{photoId}/sentences")
	SentencesView sentences(Principal principal, @PathVariable String photoId) {
		return reviewService.sentences(principal.getName(), photoId);
	}

}
