package com.chaekmeokja.auth.domain;

import jakarta.persistence.AttributeConverter;
import jakarta.persistence.Converter;

/**
 * 리프레시 토큰을 폐기한 이유({@code refresh_tokens.revoked_reason}). 탈취 감지는 이 값으로 가른다(AUTH-02).
 */
public enum RevokeReason {

    /** 갱신에 썼다. 이 토큰이 다시 오면 탈취로 본다 */
    ROTATED("rotated"),
    /** 로그아웃했다. 다시 와도 탈취로 치지 않는다 */
    LOGOUT("logout"),
    /** 탈취를 감지해 그 계정의 토큰을 모두 끊었다 */
    REUSE("reuse"),
    /** 계정을 지워 그 계정의 토큰을 모두 끊었다(SET-05) */
    ACCOUNT_DELETED("account_deleted");

    private final String value;

    RevokeReason(String value) {
        this.value = value;
    }

    @Converter(autoApply = true)
    static class DbValue implements AttributeConverter<RevokeReason, String> {

        @Override
        public String convertToDatabaseColumn(RevokeReason reason) {
            return reason == null ? null : reason.value;
        }

        @Override
        public RevokeReason convertToEntityAttribute(String value) {
            if (value == null) {
                return null;
            }
            for (RevokeReason reason : values()) {
                if (reason.value.equals(value)) {
                    return reason;
                }
            }
            throw new IllegalStateException("알 수 없는 폐기 이유: " + value);
        }
    }
}
