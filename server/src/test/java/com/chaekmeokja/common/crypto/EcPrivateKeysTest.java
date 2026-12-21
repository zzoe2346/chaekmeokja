package com.chaekmeokja.common.crypto;

import static org.assertj.core.api.Assertions.assertThat;

import java.security.KeyPair;
import java.security.KeyPairGenerator;
import java.security.spec.ECGenParameterSpec;
import java.util.ArrayList;
import java.util.Base64;
import java.util.List;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

/** 테스트 안에서 만든 키만 쓴다. 실제 키를 커밋하지 않는다. */
class EcPrivateKeysTest {

    private static final KeyPair KEY = generate();

    private static final List<String> BODY_LINES = bodyLines();

    @Test
    @DisplayName("AUTH-01 실제 줄바꿈으로 이은 PEM → 같은 키로 읽힌다")
    void realNewlines() throws Exception {
        String pem = String.join("\n", pemLines()) + "\n";

        assertThat(EcPrivateKeys.fromPem(pem).getEncoded())
                .isEqualTo(KEY.getPrivate().getEncoded());
    }

    @Test
    @DisplayName("AUTH-01 글자 \\n(역슬래시+n)으로 이은 한 줄 PEM → 같은 키로 읽힌다")
    void literalBackslashN() throws Exception {
        String pem = String.join("\\n", pemLines());

        assertThat(pem).doesNotContain("\n").contains("\\n");
        assertThat(EcPrivateKeys.fromPem(pem).getEncoded())
                .isEqualTo(KEY.getPrivate().getEncoded());
    }

    @Test
    @DisplayName("AUTH-01 줄바꿈 없이 이은 한 줄 PEM → 같은 키로 읽힌다")
    void singleLine() throws Exception {
        String pem = String.join("", pemLines());

        assertThat(EcPrivateKeys.fromPem(pem).getEncoded())
                .isEqualTo(KEY.getPrivate().getEncoded());
    }

    private static List<String> pemLines() {
        List<String> lines = new ArrayList<>();
        lines.add("-----BEGIN PRIVATE KEY-----");
        lines.addAll(BODY_LINES);
        lines.add("-----END PRIVATE KEY-----");
        return lines;
    }

    /** .p8 파일처럼 64글자마다 끊는다 */
    private static List<String> bodyLines() {
        String base64 = Base64.getEncoder().encodeToString(KEY.getPrivate().getEncoded());
        List<String> lines = new ArrayList<>();
        for (int i = 0; i < base64.length(); i += 64) {
            lines.add(base64.substring(i, Math.min(i + 64, base64.length())));
        }
        assertThat(lines).hasSizeGreaterThan(1);
        return lines;
    }

    private static KeyPair generate() {
        try {
            KeyPairGenerator generator = KeyPairGenerator.getInstance("EC");
            generator.initialize(new ECGenParameterSpec("secp256r1"));
            return generator.generateKeyPair();
        } catch (Exception e) {
            throw new IllegalStateException(e);
        }
    }
}
