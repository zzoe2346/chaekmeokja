package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.ApiResponse;
import com.chaekmeokja.acceptance.support.Concurrently;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 되짚어 보기를 마친 세션에는 임시 저장이 닿지 않는다( 1번, Decisions R1). 완료와 겹친 PUT은 확정에 반영되거나 409로 막힌다.
 */
class Rev04DraftClosedTest extends AcceptanceTest {

    private static final int ROUNDS = 10;

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-04 V19 마친 세션에 PUT → 409 SESSION_CLOSED, draft 그대로")
    void completedSessionRejectsDraft() {
        TestUser user = signUp();
        DraftRows drafts = new DraftRows(dataSource);
        Reviewing s = CompleteSetup.standard(user, new WorkerResults(dataSource), "마친 뒤 고칠 책");
        // 대조: 마치기 전에는 저장된다
        expectJson(DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.selections(range(1, 1))), 200);
        expectJson(CompleteRequests.complete(user, s.sessionId()), 200);

        expectError(
                DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.selections(range(3, 3))),
                409,
                "SESSION_CLOSED");
        assertThat(drafts.draftSelections(s.photoId())).containsExactly(List.of(1, 1));
    }

    @Test
    @DisplayName(
            "REV-04 V21 마지막 PUT과 완료를 동시에 × 10회 → 매번 (PUT 200이고 그 선택이 확정에 반영) 또는 (PUT 409 SESSION_CLOSED), 완료 뒤 review_drafts가 확정과 다른 경우는 없다")
    void lastDraftRacesCompletion() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        DraftRows drafts = new DraftRows(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);

        for (int round = 0; round < ROUNDS; round++) {
            Reviewing s = CompleteSetup.standard(user, worker, "겹쳐 마칠 책 " + round);
            expectJson(DraftRequests.put(user, s.sessionId(), s.photoId(), DraftRequests.selections(range(1, 1))), 200);

            List<ApiResponse> responses = Concurrently.run(
                    2,
                    i -> i == 0
                            ? ApiResponse.of(DraftRequests.put(
                                    user, s.sessionId(), s.photoId(), DraftRequests.selections(range(3, 3))))
                            : ApiResponse.of(CompleteRequests.complete(user, s.sessionId())));
            ApiResponse put = responses.get(0);
            ApiResponse complete = responses.get(1);

            String at = "회차 " + round;
            assertThat(complete.status()).as(at + " 완료").isEqualTo(200);
            assertThat(put.status()).as(at + " PUT").isIn(200, 409);
            if (put.status() == 200) {
                assertThat(rows.confirmedRanges(s.photoId()))
                        .as(at + " PUT 200이면 그 선택이 확정")
                        .containsExactly(List.of(3, 3));
            } else {
                assertThat(put.body().get("code").asString())
                        .as(at + " PUT 409")
                        .isEqualTo("SESSION_CLOSED");
                assertThat(rows.confirmedRanges(s.photoId()))
                        .as(at + " PUT 409면 앞 선택이 확정")
                        .containsExactly(List.of(1, 1));
            }
            if (drafts.draftCount(s.photoId()) > 0) {
                assertThat(drafts.draftSelections(s.photoId()))
                        .as(at + " 남은 draft는 확정과 같다")
                        .isEqualTo(rows.confirmedRanges(s.photoId()));
            }
        }
    }
}
