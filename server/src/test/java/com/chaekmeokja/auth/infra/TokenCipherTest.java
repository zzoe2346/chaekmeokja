package com.chaekmeokja.auth.infra;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.Base64;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class TokenCipherTest {

    private final TokenCipher cipher = new TokenCipher(properties(new byte[32]));

    @Test
    @DisplayName("암호화한 값은 원문이 드러나지 않고, 같은 키로 풀면 원문이 된다")
    void roundTrip() {
        String stored = cipher.encrypt("r-apple-refresh-token");

        assertThat(stored).doesNotContain("r-apple-refresh-token");
        assertThat(cipher.decrypt(stored)).isEqualTo("r-apple-refresh-token");
    }

    @Test
    @DisplayName("같은 원문도 매번 다른 값이 된다(IV를 매번 새로 뽑는다)")
    void freshIvEachTime() {
        assertThat(cipher.encrypt("same")).isNotEqualTo(cipher.encrypt("same"));
    }

    @Test
    @DisplayName("키가 32바이트가 아니면 서버가 뜨지 않는다")
    void rejectsWrongKeyLength() {
        assertThatThrownBy(() -> new TokenCipher(properties(new byte[16]))).isInstanceOf(IllegalStateException.class);
    }

    private static AuthProperties properties(byte[] key) {
        return new AuthProperties(
                "unused",
                Base64.getEncoder().encodeToString(key),
                new AuthProperties.Apple(null, null, null, null, "http://jwks", "http://token", "http://revoke"));
    }
}
