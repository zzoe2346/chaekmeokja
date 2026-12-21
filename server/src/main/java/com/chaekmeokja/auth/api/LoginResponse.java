package com.chaekmeokja.auth.api;

import com.chaekmeokja.auth.application.LoginResult;
import com.fasterxml.jackson.annotation.JsonProperty;
import java.util.List;
import org.jspecify.annotations.Nullable;

/**
 * {@code POST /auth/{provider}/login} 200 응답. {@code user.emailMasked}는 이메일이 없으면 {@code null}이어도 키는 내려준다.
 */
record LoginResponse(
        String accessToken,
        String refreshToken,
        long expiresIn,
        // boolean 칸 이름이 is로 시작하면 Jackson이 "newUser"로 내보낼 수 있어 이름을 박아 둔다
        @JsonProperty("isNewUser") boolean isNewUser,
        User user) {

    record User(String id, List<String> providers, @Nullable String emailMasked) {}

    static LoginResponse from(LoginResult result) {
        return new LoginResponse(
                result.accessToken(),
                result.refreshToken(),
                result.expiresIn(),
                result.newUser(),
                new User(
                        result.user().publicId(),
                        result.providers(),
                        result.user().emailMasked()));
    }
}
