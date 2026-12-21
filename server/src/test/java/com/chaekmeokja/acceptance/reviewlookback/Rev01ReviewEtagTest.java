package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.web.servlet.client.EntityExchangeResult;

/**
 * REV-01 조회 되풀이: {@code GET /sessions/{sessionId}/review}가 {@code ETag}를 주고, {@code If-None-Match}가 같으면
 * {@code 304}, 본문 없음.
 */
class Rev01ReviewEtagTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-01 V8 같은 조회를 If-None-Match로 → 304 / 사이에 PUT하면 → 200, 새 ETag")
    void notModifiedUntilDraftChanges() {
        TestUser user = signUp();
        WorkerResults worker = new WorkerResults(dataSource);
        String sessionId = ReviewSetup.startSession(user);
        String photoId = ReviewSetup.registerPhoto(user, sessionId, 1);
        ReviewSetup.endSession(user, sessionId);
        worker.standardPhoto(photoId);

        EntityExchangeResult<byte[]> first = ReviewRequests.get(user, sessionId)
                .expectStatus()
                .isEqualTo(200)
                .expectBody()
                .returnResult();
        String etag = first.getResponseHeaders().getETag();
        assertThat(etag).isNotBlank();

        DraftRequests.getIfNoneMatch(user, sessionId, etag)
                .expectStatus()
                .isEqualTo(304)
                .expectBody()
                .isEmpty();

        expectJson(
                DraftRequests.put(user, sessionId, photoId, DraftRequests.selections(DraftRequests.range(1, 1))), 200);

        EntityExchangeResult<byte[]> changed = DraftRequests.getIfNoneMatch(user, sessionId, etag)
                .expectStatus()
                .isEqualTo(200)
                .expectBody()
                .returnResult();
        String newEtag = changed.getResponseHeaders().getETag();
        assertThat(newEtag).isNotBlank().isNotEqualTo(etag);
    }
}
