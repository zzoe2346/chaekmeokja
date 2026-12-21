package com.chaekmeokja.common.web;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class RequestIdFilterTest {

    @Test
    @DisplayName("들어온 X-Request-Id가 짧은 영숫자·하이픈이면 그대로 쓴다")
    void keepsAcceptableId() {
        assertThat(RequestIdFilter.resolve("ios-3f2a-01")).isEqualTo("ios-3f2a-01");
    }

    @Test
    @DisplayName("없거나 이상한 값(공백·개행·64자 초과)이면 새 UUID를 만든다")
    void replacesOthers() {
        assertThat(RequestIdFilter.resolve(null)).hasSize(36);
        assertThat(RequestIdFilter.resolve("a b\nINFO fake log")).hasSize(36);
        assertThat(RequestIdFilter.resolve("x".repeat(65))).hasSize(36);
    }
}
