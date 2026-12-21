package com.chaekmeokja.user;

/**
 * 푸시를 받을 기기 하나(reminder).
 *
 * @param deviceId 기기 ID(앱이 만든 UUID, 소문자)
 * @param pushToken APNs 기기 토큰. 로그에 남기지 않는다
 */
public record PushTarget(String deviceId, String pushToken) {

    /** 토큰이 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "PushTarget[deviceId=" + deviceId + "]";
    }
}
