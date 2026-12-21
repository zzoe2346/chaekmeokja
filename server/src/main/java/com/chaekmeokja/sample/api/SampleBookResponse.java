package com.chaekmeokja.sample.api;

import com.chaekmeokja.sample.application.SampleBookView;

/**
 * {@code POST /onboarding/sample-book} 200 응답. 같은 사용자는 늘 같은 ID를 받는다(책을 지우기 전까지).
 *
 * @param bookId 예시 책(bk_…)
 * @param sessionId 되짚어 보기를 할 세션(se_…). {@code GET /sessions/{id}/review}로 연다
 * @param photoId 예시 사진(ph_…)
 */
record SampleBookResponse(String bookId, String sessionId, String photoId) {

    static SampleBookResponse from(SampleBookView view) {
        return new SampleBookResponse(view.bookId(), view.sessionId(), view.photoId());
    }
}
