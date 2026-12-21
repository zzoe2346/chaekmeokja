package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;

/**
 * 남의 세션에는 조회·임시 저장·완료가 닿지 않는다( 각 API의 "남의 세션은 404").
 */
class Rev12OtherUserSessionTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-12 V47 남의 세션에 조회·PUT·완료 → 404, 남의 draft·세션 상태 그대로 / 내 세션 → 200")
    void otherUsersSessionIsHidden() {
        TestUser owner = signUp();
        TestUser stranger = signUp();
        DraftRows drafts = new DraftRows(dataSource);
        HighlightRows rows = new HighlightRows(dataSource);
        Reviewing s = CompleteSetup.standard(owner, new WorkerResults(dataSource), "주인만 볼 책");
        expectJson(DraftRequests.put(owner, s.sessionId(), s.photoId(), DraftRequests.selections(range(1, 1))), 200);

        expectError(ReviewRequests.get(stranger, s.sessionId()), 404, "NOT_FOUND");
        expectError(
                DraftRequests.put(stranger, s.sessionId(), s.photoId(), DraftRequests.selections(range(3, 3))),
                404,
                "NOT_FOUND");
        expectError(CompleteRequests.complete(stranger, s.sessionId()), 404, "NOT_FOUND");

        assertThat(drafts.draftSelections(s.photoId())).containsExactly(List.of(1, 1));
        assertThat(rows.sessionStatus(s.sessionId())).isEqualTo("reviewing");
        assertThat(rows.reviewCompletedAt(s.sessionId())).isNull();
        assertThat(rows.countOfSession(s.sessionId())).isZero();

        // 대조: 주인은 셋 다 된다
        expectJson(ReviewRequests.get(owner, s.sessionId()), 200);
        expectJson(DraftRequests.put(owner, s.sessionId(), s.photoId(), DraftRequests.selections(range(3, 3))), 200);
        expectJson(CompleteRequests.complete(owner, s.sessionId()), 200);
        assertThat(rows.sessionStatus(s.sessionId())).isEqualTo("done");
        assertThat(rows.confirmedRanges(s.photoId())).containsExactly(List.of(3, 3));
    }
}
