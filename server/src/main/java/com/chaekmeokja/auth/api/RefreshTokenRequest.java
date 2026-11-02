package com.chaekmeokja.auth.api;

import jakarta.validation.constraints.NotBlank;

/** {@code POST /auth/refresh}와 {@code POST /auth/logout}의 본문 */
record RefreshTokenRequest(@NotBlank String refreshToken) {
}
