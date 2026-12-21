package com.chaekmeokja.common.id;

import java.security.SecureRandom;
import org.springframework.stereotype.Component;

/**
 * 밖으로 내보내는 ID를 만든다: 종류 접두어 + {@code _} + base62 20자. 예: {@code bk_8f3kQ2...}.
 * <p>
 * DB PK(bigint)는 순서가 드러나 다른 사용자의 리소스를 짐작하게 하므로 내보내지 않는다.
 * 20자 base62는 약 119비트라 충돌을 신경 쓰지 않아도 되고, 칼럼의 유일 제약이 마지막으로 막는다.
 */
@Component
public class PublicIdGenerator {

    static final int RANDOM_LENGTH = 20;

    private static final char[] ALPHABET =
            "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".toCharArray();

    private final SecureRandom random = new SecureRandom();

    public String generate(IdPrefix prefix) {
        StringBuilder id = new StringBuilder(prefix.value().length() + 1 + RANDOM_LENGTH);
        id.append(prefix.value()).append('_');
        for (int i = 0; i < RANDOM_LENGTH; i++) {
            id.append(ALPHABET[random.nextInt(ALPHABET.length)]);
        }
        return id.toString();
    }
}
