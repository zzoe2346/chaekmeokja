package com.chaekmeokja.reminder.application;

import java.time.Instant;

/**
 * 복습 푸시 한 통. 문장 글은 저장하지 않고 보낼 때만 담는다.
 *
 * @param reviewPublicId rv_…, {@code apns-collapse-id}로도 쓴다
 * @param highlightPublicId hl_…
 * @param title 알림 제목
 * @param body 알림 본문(문장), 없으면 {@code null}
 * @param expiresAt 이 시각이 지나면 애플이 버린다(정한 시각 + 늦은 한도)
 */
public record PushMessage(
        String reviewPublicId, String highlightPublicId, String title, String body, Instant expiresAt) {

    /** 문장 글이 로그에 찍히지 않게 가린다 */
    @Override
    public String toString() {
        return "PushMessage[reviewPublicId=" + reviewPublicId + "]";
    }
}
