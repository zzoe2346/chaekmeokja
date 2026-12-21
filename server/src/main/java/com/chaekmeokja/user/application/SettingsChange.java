package com.chaekmeokja.user.application;

/**
 * {@code PATCH /me/settings}로 바꿀 칸. {@code null}이면 보내지 않은 칸이라 그대로 둔다(보낸 {@code null}은 api가 422로 막는다).
 *
 * @param reviewTime 사용자 현지 시각 {@code "HH:mm"}. 검사는 {@link MeService}가 한다
 * @param timeZone IANA 시간대 이름. 검사는 {@link MeService}가 한다
 */
public record SettingsChange(
        Boolean reviewEnabled, String reviewTime, String timeZone, Boolean hidePreview, Boolean notificationAsked) {}
