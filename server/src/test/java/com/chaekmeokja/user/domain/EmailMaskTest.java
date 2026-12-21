package com.chaekmeokja.user.domain;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class EmailMaskTest {

    @Test
    @DisplayName("앞 두 글자 + *** + 도메인(API 예시 tj***@icloud.com)")
    void masksLocalPart() {
        assertThat(EmailMask.mask("tjdgns@icloud.com")).isEqualTo("tj***@icloud.com");
    }

    @Test
    @DisplayName("앞부분이 두 글자 이하면 한 글자만 남겨 전부 드러나지 않게 한다")
    void shortLocalPartKeepsOneChar() {
        assertThat(EmailMask.mask("tj@icloud.com")).isEqualTo("t***@icloud.com");
        assertThat(EmailMask.mask("a@b.com")).isEqualTo("a***@b.com");
    }

    @Test
    @DisplayName("이메일이 없으면 null, @가 없는 값은 전부 가린다")
    void missingOrMalformed() {
        assertThat(EmailMask.mask(null)).isNull();
        assertThat(EmailMask.mask("no-at-sign")).isEqualTo("***");
    }
}
