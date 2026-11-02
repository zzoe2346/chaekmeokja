package com.chaekmeokja.auth.api;

import jakarta.validation.constraints.NotBlank;

/**
 * {@code POST /auth/{provider}/login} 요청. 공급자마다 필요한 칸이 달라서 {@code token}만 여기서 막고,
 * 애플의 {@code authorizationCode}는 애플 검증기가 막는다(둘 다 422 VALIDATION_FAILED).
 */
record LoginRequest(@NotBlank String token, String authorizationCode, String nonce) {
}
