package com.chaekmeokja.acceptance.reviewlookback;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectLoginRequired;

import com.chaekmeokja.acceptance.reviewlookback.CompleteSetup.Reviewing;
import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import com.chaekmeokja.acceptance.support.WorkerResults;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

/**
 * 되짚어 보기의 다섯 API는 로그인이 필요하다( Verify "로그인 필요").
 * 실제로 있는 세션·사진 ID로 부르고, {@link com.chaekmeokja.acceptance.support.ApiAssertions#expectLoginRequired}가
 * 토큰 없음과 발급하지 않은 토큰을 함께 본다.
 */
class Rev12LoginRequiredTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName("REV-12 V49 조회·다른 문장·원본 보기·PUT·완료 다섯 API 모두 토큰 없음 → 401 UNAUTHORIZED")
    void allFiveNeedLogin() {
        TestUser owner = signUp();
        Reviewing s = CompleteSetup.standard(owner, new WorkerResults(dataSource), "로그인해야 볼 책");

        expectLoginRequired(
                api(),
                c -> c.get().uri("/sessions/{sessionId}/review", s.sessionId()).exchange());
        expectLoginRequired(
                api(),
                c -> c.get().uri("/photos/{photoId}/sentences", s.photoId()).exchange());
        expectLoginRequired(
                api(), c -> c.get().uri("/photos/{photoId}/image", s.photoId()).exchange());
        expectLoginRequired(
                api(),
                c -> c.put()
                        .uri("/sessions/{sessionId}/review/photos/{photoId}", s.sessionId(), s.photoId())
                        .contentType(MediaType.APPLICATION_JSON)
                        .body(DraftRequests.selections())
                        .exchange());
        expectLoginRequired(
                api(),
                c -> c.post()
                        .uri("/sessions/{sessionId}/review/complete", s.sessionId())
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .exchange());
    }
}
