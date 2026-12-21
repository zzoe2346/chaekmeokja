package com.chaekmeokja.acceptance.photocapture;

import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;
import static com.chaekmeokja.acceptance.support.ApiAssertions.expectJson;
import static org.assertj.core.api.Assertions.assertThat;

import com.chaekmeokja.acceptance.support.AcceptanceTest;
import com.chaekmeokja.acceptance.support.TestUser;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import tools.jackson.databind.JsonNode;

/**
 * CAP-05 같은 사진은 같은 키로 하나, 그 지문에 {@code clientOcr}가 들어간다(ADR 0010). 그래서 앱은 같은 사진에 처음 만든 OCR 결과를 그대로
 * 다시 보낸다(CAP-07).
 */
class Cap05ClientOcrSameKeyTest extends AcceptanceTest {

    @Autowired
    private DataSource dataSource;

    @Test
    @DisplayName(
            "CAP-05 V7 같은 키·같은 clientOcr로 다시 → 200, 같은 photoId / 같은 키에 단어 상자 하나만 다른 clientOcr → 422 IDEMPOTENCY_KEY_REUSED")
    void sameKeyComparesClientOcr() {
        TestUser user = signUp();
        String sessionId = SessionRequests.startWithNewBook(user);
        PhotoRows rows = new PhotoRows(dataSource);
        String key = UUID.randomUUID().toString();

        Map<String, Object> first = PhotoRequests.body(1, 812345);
        first.put("clientOcr", ClientOcrBodies.valid());
        JsonNode registered = expectJson(PhotoRequests.register(user, sessionId, key, first), 201);

        Map<String, Object> same = PhotoRequests.body(1, 812345);
        same.put("clientOcr", ClientOcrBodies.valid());
        JsonNode again = expectJson(PhotoRequests.register(user, sessionId, key, same), 200);
        assertThat(again.get("photoId").asString())
                .isEqualTo(registered.get("photoId").asString());

        // 모양은 그대로 맞고(검사에 걸리지 않고) 첫 단어 상자의 x만 0.08 → 0.0801
        Map<String, Object> movedOcr = ClientOcrBodies.valid();
        ClientOcrBodies.boxOf(ClientOcrBodies.firstWord(movedOcr)).put("x", 0.0801);
        Map<String, Object> moved = PhotoRequests.body(1, 812345);
        moved.put("clientOcr", movedOcr);
        expectError(PhotoRequests.register(user, sessionId, key, moved), 422, "IDEMPOTENCY_KEY_REUSED");

        assertThat(rows.countOfUser(user.id())).isEqualTo(1);
    }
}
