package com.chaekmeokja.common.id;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashSet;
import java.util.Set;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class PublicIdGeneratorTest {

    private final PublicIdGenerator generator = new PublicIdGenerator();

    @Test
    @DisplayName("접두어_ + base62 20자")
    void format() {
        assertThat(generator.generate(IdPrefix.BOOK)).matches("bk_[0-9A-Za-z]{20}");
        assertThat(generator.generate(IdPrefix.USER)).startsWith("us_");
    }

    @Test
    @DisplayName("만 개를 만들어도 겹치지 않는다")
    void unique() {
        Set<String> ids = new HashSet<>();
        for (int i = 0; i < 10_000; i++) {
            ids.add(generator.generate(IdPrefix.SESSION));
        }
        assertThat(ids).hasSize(10_000);
    }
}
