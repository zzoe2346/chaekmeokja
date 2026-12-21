package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.ArrayList;
import java.util.List;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * REV-10 직접 입력을 임시 저장한다: {@code manualTexts}는 각 1~500자, 사진당 10개까지(P-REV-04). 어긋나면
 * {@code 422 VALIDATION_FAILED}.
 */
class Rev10ManualTextsTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "REV-10 P-REV-04 V15 manualTexts 500자 → 200 / 1001자·빈 문자열 → 422 VALIDATION_FAILED / 10개 → 200, 11개 → 422")
    void manualTextLengthAndCount() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).standardPhoto(photoId);

        String text500 = "가".repeat(500);
        expectJson(
                DraftRequests.put(user, sessionId, photoId, DraftRequests.body(List.of(), List.of(text500), false)),
                200);
        JsonNode draft = ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId)
                .get("draft");
        assertThat(draft.get("manualTexts")).hasSize(1);
        assertThat(draft.get("manualTexts").get(0).asString()).isEqualTo(text500);

        expectError(
                DraftRequests.put(
                        user, sessionId, photoId, DraftRequests.body(List.of(), List.of("가".repeat(1001)), false)),
                422,
                "VALIDATION_FAILED");
        expectError(
                DraftRequests.put(user, sessionId, photoId, DraftRequests.body(List.of(), List.of(""), false)),
                422,
                "VALIDATION_FAILED");

        expectJson(DraftRequests.put(user, sessionId, photoId, DraftRequests.body(List.of(), texts(10), false)), 200);
        assertThat(ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId)
                        .get("draft")
                        .get("manualTexts"))
                .hasSize(10);

        expectError(
                DraftRequests.put(user, sessionId, photoId, DraftRequests.body(List.of(), texts(11), false)),
                422,
                "VALIDATION_FAILED");
    }

    private static List<String> texts(int count) {
        List<String> texts = new ArrayList<>();
        for (int i = 1; i <= count; i++) {
            texts.add("직접 입력한 문장 " + i);
        }
        return texts;
    }
}
