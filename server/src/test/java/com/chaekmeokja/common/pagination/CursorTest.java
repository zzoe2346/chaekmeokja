package com.chaekmeokja.common.pagination;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import java.nio.charset.StandardCharsets;
import java.util.Base64;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class CursorTest {

    @Test
    @DisplayName("감싼 커서를 풀면 → 같은 정렬 값과 public_id")
    void roundTrip() {
        Cursor cursor = new Cursor("2026-11-02T00:01:00Z", "bk_8f3kQ2abcdefghijklmn");

        assertThat(Cursor.decode(cursor.encode())).isEqualTo(cursor);
    }

    @Test
    @DisplayName("커서는 base64url이고, 풀어 보면 정렬 값과 public_id만 있다(내부 bigint 없음)")
    void containsOnlySortValueAndPublicId() {
        String encoded = new Cursor("2026-11-02T00:01:00Z", "bk_8f3kQ2abcdefghijklmn").encode();

        assertThat(encoded).matches("[A-Za-z0-9_-]+");
        String raw = new String(Base64.getUrlDecoder().decode(encoded), StandardCharsets.UTF_8);
        assertThat(raw.replace("2026-11-02T00:01:00Z", "").replace("bk_8f3kQ2abcdefghijklmn", ""))
                .as("두 값을 빼면 구분자만 남는다")
                .matches("\\W*");
    }

    @Test
    @DisplayName("풀 수 없는 커서는 → 400 BAD_REQUEST")
    void brokenCursor() {
        for (String broken :
                new String[] {"", "%%%", "AAAA", Base64.getUrlEncoder().encodeToString("x".getBytes())}) {
            assertThatThrownBy(() -> Cursor.decode(broken))
                    .as(broken)
                    .isInstanceOfSatisfying(
                            BusinessException.class,
                            e -> assertThat(e.errorCode()).isEqualTo(ErrorCode.BAD_REQUEST));
        }
    }
}
