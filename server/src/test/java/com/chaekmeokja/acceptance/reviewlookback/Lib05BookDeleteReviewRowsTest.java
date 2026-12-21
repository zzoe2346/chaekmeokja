package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * LIB-05 책을 지우면 그 책 세션 사진에서 나온 {@code page_sentences}·{@code review_drafts}·{@code highlights} 행도 함께 지워진다
 * (세 표의 {@code ON DELETE CASCADE}).
 * 두 책 모두 마친 세션(문장·확정 행)과 {@code reviewing} 세션(임시 저장 행)을 하나씩 두어, 완료가 임시 저장을 남기든 지우든
 * 세 표 모두 "지운 책은 없음"과 "다른 책 그대로"를 볼 수 있게 한다.
 */
class Lib05BookDeleteReviewRowsTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("LIB-05 V43 마친 세션의 책 삭제 → 204, 그 세션 사진의 page_sentences·review_drafts·highlights 행 없음 / 다른 책의 행은 그대로")
    void deleteBookRemovesReviewRows() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        ReviewDeleteRows rows = new ReviewDeleteRows(dataSource);

        // 지울 책: 마친 세션 하나, 임시 저장만 한 reviewing 세션 하나
        String deletedBook = BookRequests.addId(user, "지울 책");
        long deletedCompleted = rows.imageId(completedPhoto(user, worker, deletedBook));
        long deletedReviewing = rows.imageId(reviewingPhoto(user, worker, deletedBook));
        assertThat(rows.sentences(deletedCompleted)).isEqualTo(10);
        assertThat(rows.highlights(deletedCompleted)).isPositive();
        assertThat(rows.drafts(deletedReviewing)).isEqualTo(1);

        // 남길 책: 같은 모양
        String keptBook = BookRequests.addId(user, "남길 책");
        long keptCompleted = rows.imageId(completedPhoto(user, worker, keptBook));
        long keptReviewing = rows.imageId(reviewingPhoto(user, worker, keptBook));
        long keptHighlights = rows.highlights(keptCompleted);
        assertThat(keptHighlights).isPositive();

        BookRequests.delete(user, deletedBook).expectStatus().isNoContent();

        for (long image : new long[] {deletedCompleted, deletedReviewing}) {
            assertThat(rows.sentences(image)).isZero();
            assertThat(rows.drafts(image)).isZero();
            assertThat(rows.highlights(image)).isZero();
        }

        assertThat(rows.sentences(keptCompleted)).isEqualTo(10);
        assertThat(rows.highlights(keptCompleted)).isEqualTo(keptHighlights);
        assertThat(rows.sentences(keptReviewing)).isEqualTo(10);
        assertThat(rows.drafts(keptReviewing)).isEqualTo(1);
    }

    /** 이 책으로 세션을 시작해 표준 사진 한 장을 등록·임시 저장하고 되짚어 보기를 마친 뒤 사진 ID를 돌려준다 */
    private static String completedPhoto(TestUser user, WorkerResults worker, String bookId) {
        String sessionId = BookRequests.startSession(user, bookId);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(photoId);
        expectJson(DraftRequests.put(user, sessionId, photoId, DraftRequests.selections(range(1, 2))), 200);
        expectJson(CompleteRequests.complete(user, sessionId), 200);
        return photoId;
    }

    /** 이 책으로 세션을 시작해 표준 사진 한 장을 등록하고 끝내 임시 저장만 한({@code reviewing}) 사진 ID를 돌려준다 */
    private static String reviewingPhoto(TestUser user, WorkerResults worker, String bookId) {
        String sessionId = BookRequests.startSession(user, bookId);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(photoId);
        expectJson(DraftRequests.put(user, sessionId, photoId, DraftRequests.selections(range(3, 3))), 200);
        return photoId;
    }
}
