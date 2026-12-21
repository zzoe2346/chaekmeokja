package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.List;
import java.util.Map;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * CAP-06 임시 저장하면서 쪽 번호를 고친다: {@code pageNumber}가 본문에 있으면 바꾸고({@code null}이면 지움, 1~9999), 없으면
 * 그대로 둔다( 4번).
 * 등록 때 쪽 번호는 158이다({@link ReviewSetup}).
 */
class Cap06DraftPageNumberTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("CAP-06 V17 pageNumber 200 → 조회의 그 사진 pageNumber 200 / 키 없음 → 그대로 / null → 지워짐 / 0 → 422")
    void pageNumberWithDraft() {
        TestUser user = signUp();
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        new WorkerResults(dataSource).standardPhoto(photoId);

        expectJson(DraftRequests.put(user, sessionId, photoId, withPageNumber(200)), 200);
        assertThat(pageNumber(user, sessionId, photoId).asInt()).isEqualTo(200);

        // 키 없음
        expectJson(DraftRequests.put(user, sessionId, photoId, DraftRequests.body(List.of(), List.of(), false)), 200);
        assertThat(pageNumber(user, sessionId, photoId).asInt()).isEqualTo(200);

        expectJson(DraftRequests.put(user, sessionId, photoId, withPageNumber(null)), 200);
        JsonNode cleared = pageNumber(user, sessionId, photoId);
        assertThat(cleared).isNotNull();
        assertThat(cleared.isNull()).isTrue();

        expectError(DraftRequests.put(user, sessionId, photoId, withPageNumber(0)), 422, "VALIDATION_FAILED");
    }

    private static Map<String, Object> withPageNumber(Integer pageNumber) {
        Map<String, Object> body = DraftRequests.body(List.of(), List.of(), false);
        body.put("pageNumber", pageNumber);
        return body;
    }

    private static JsonNode pageNumber(TestUser user, String sessionId, String photoId) {
        return ReviewRequests.photo(ReviewRequests.review(user, sessionId), photoId)
                .get("pageNumber");
    }
}
