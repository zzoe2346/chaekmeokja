package com.chaekmeokja.auth.api;

import com.chaekmeokja.auth.application.TokenRefreshService;

/** {@code POST /auth/refresh} 200 응답. login 응답에서 {@code isNewUser}·{@code user}를 뺀 모양 */
record RefreshResponse(String accessToken, String refreshToken, long expiresIn) {

    static RefreshResponse from(TokenRefreshService.Refreshed refreshed) {
        return new RefreshResponse(refreshed.accessToken(), refreshed.refreshToken(), refreshed.expiresIn());
    }
}
