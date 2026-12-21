package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.reviewlookback.DraftRequests.range;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-04·13 고른 범위를 임시 저장하고 이어서 한다: {@code PUT /sessions/{sessionId}/review/photos/{photoId}}가 사진 한 장의
 * 선택을 통째로 바꾸고 조회의 {@code draft}로 돌려준다. 틀린 범위는 {@code 422 INVALID_SELECTION}.
 * <p>
 * 사진은 표준 사진(문장 10개, {@link WorkerResults#standardPhoto})이다. 행 수와 실패 뒤 저장된 값은 {@link DraftRows}로 DB에서 본다.
 */
class Rev04DraftSelectionsTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-04 V12 [1~1], [2~2](나눔) 저장 → 200, 조회의 draft.selections가 그대로 두 개(합쳐지지 않음)")
    void splitSelectionsStaySplit() {
        TestUser user = signUp();
        String[] ids = reviewingStandardPhoto(user);

        expectJson(DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(1, 1), range(2, 2))), 200);

        JsonNode draft = ReviewRequests.photo(ReviewRequests.review(user, ids[0]), ids[1])
                .get("draft");
        assertThat(DraftRequests.selectionsOf(draft)).containsExactly(List.of(1, 1), List.of(2, 2));
        assertThat(draft.get("manualTexts").isEmpty()).isTrue();
        assertThat(draft.get("skipped").asBoolean()).isFalse();
    }

    @Test
    @DisplayName("REV-13 V13 같은 사진에 두 번째 PUT([1~2]만) → 조회 draft가 두 번째 것만, review_drafts 행 1개")
    void secondPutReplacesWholeDraft() {
        TestUser user = signUp();
        DraftRows rows = new DraftRows(dataSource);
        String[] ids = reviewingStandardPhoto(user);
        expectJson(DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(1, 1), range(2, 2))), 200);

        expectJson(DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(1, 2))), 200);

        JsonNode draft = ReviewRequests.photo(ReviewRequests.review(user, ids[0]), ids[1])
                .get("draft");
        assertThat(DraftRequests.selectionsOf(draft)).containsExactly(List.of(1, 2));
        assertThat(rows.draftCount(ids[1])).isEqualTo(1);
    }

    @Test
    @DisplayName(
            "REV-04 V14 범위 [9~9] → 200 / [9~10](문장 밖), [3~1], [1~2]+[2~3](겹침) → 각 422 INVALID_SELECTION, 이전 draft 그대로 / [1~2]+[3~3] → 200")
    void selectionRangesAreChecked() {
        TestUser user = signUp();
        DraftRows rows = new DraftRows(dataSource);
        String[] ids = reviewingStandardPhoto(user);

        expectJson(DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(9, 9))), 200);
        assertThat(rows.draftSelections(ids[1])).containsExactly(List.of(9, 9));

        expectError(
                DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(9, 10))),
                422,
                "INVALID_SELECTION");
        assertThat(rows.draftSelections(ids[1])).as("[9~10] 뒤").containsExactly(List.of(9, 9));

        expectError(
                DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(3, 1))),
                422,
                "INVALID_SELECTION");
        assertThat(rows.draftSelections(ids[1])).as("[3~1] 뒤").containsExactly(List.of(9, 9));

        expectError(
                DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(1, 2), range(2, 3))),
                422,
                "INVALID_SELECTION");
        assertThat(rows.draftSelections(ids[1])).as("겹침 뒤").containsExactly(List.of(9, 9));

        // 대조: 이웃하지만 겹치지 않는 범위는 된다
        expectJson(DraftRequests.put(user, ids[0], ids[1], DraftRequests.selections(range(1, 2), range(3, 3))), 200);
        assertThat(rows.draftSelections(ids[1])).containsExactly(List.of(1, 2), List.of(3, 3));
    }

    @Test
    @DisplayName("REV-04 V16 skipped true + selections 있음 → 422 / skipped true만 → 200")
    void skippedMustBeEmpty() {
        TestUser user = signUp();
        DraftRows rows = new DraftRows(dataSource);
        String[] ids = reviewingStandardPhoto(user);

        expectError(
                DraftRequests.put(
                        user, ids[0], ids[1], DraftRequests.body(DraftRequests.ranges(range(1, 1)), List.of(), true)),
                422,
                "VALIDATION_FAILED");
        assertThat(rows.draftCount(ids[1])).isZero();

        JsonNode saved = expectJson(
                DraftRequests.put(user, ids[0], ids[1], DraftRequests.body(List.of(), List.of(), true)), 200);
        assertThat(saved.get("draft").get("skipped").asBoolean()).isTrue();

        JsonNode draft = ReviewRequests.photo(ReviewRequests.review(user, ids[0]), ids[1])
                .get("draft");
        assertThat(draft.get("skipped").asBoolean()).isTrue();
        assertThat(draft.get("selections").isEmpty()).isTrue();
        assertThat(draft.get("manualTexts").isEmpty()).isTrue();
    }

    /** 표준 사진 한 장이 있는 {@code reviewing} 세션. {@code [sessionId, photoId]} */
    private String[] reviewingStandardPhoto(TestUser user) {
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).standardPhoto(photoId);
        return new String[] {sessionId, photoId};
    }
}
