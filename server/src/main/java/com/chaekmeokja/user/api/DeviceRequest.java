package com.chaekmeokja.user.api;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

/**
 * {@code PUT /me/devices/{deviceId}} 본문. 틀리면 422 VALIDATION_FAILED.
 *
 * @param platform 이 단계는 {@code ios}만
 */
record DeviceRequest(
        @NotBlank @Pattern(regexp = "ios", message = "ios만 등록할 수 있어요")
        String platform,

        @NotBlank String pushToken,
        @NotBlank String appVersion) {}
