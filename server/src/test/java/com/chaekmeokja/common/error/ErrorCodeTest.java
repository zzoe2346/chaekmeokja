package com.chaekmeokja.common.error;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class ErrorCodeTest {

    @Test
    @DisplayName("모든 ErrorCode에 화면에 띄울 기본 문구가 있다")
    void everyCodeHasMessage() {
        assertThat(ErrorCode.values())
                .allSatisfy(c -> assertThat(c.defaultMessage()).isNotBlank());
    }
}
