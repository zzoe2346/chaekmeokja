package com.chaekmeokja.reminder.application;

import com.chaekmeokja.user.PushTarget;
import java.util.List;

/** 기기들에 푸시를 보낸다. 실제는 APNs({@code infra/apns}). 트랜잭션 밖에서 부른다 */
public interface PushSender {

    /** 기기마다 결과 하나. 순서는 {@code targets}와 같다. 던지지 않는다 */
    List<DeviceResult> send(PushMessage message, List<PushTarget> targets);

    /** 기기 하나의 결과 */
    record DeviceResult(String deviceId, Outcome outcome) {}

    /** 푸시 보내기의 결과 나누기 */
    enum Outcome {

        /** 애플이 받았다(200) */
        SENT,
        /** 시간 초과. 갔을 수도 있어 보낸 것으로 본다(최대 한 번) */
        MAYBE_SENT,
        /** 확실히 안 갔다(연결 실패, 429, 500, 503). 다시 보내도 된다(P-RVW-05) */
        RETRYABLE,
        /** 기기 토큰이 무효다(410 Unregistered, 400 BadDeviceToken·DeviceTokenNotForTopic). 기기 행을 지운다 */
        INVALID_DEVICE,
        /** 그 밖(403 인증 토큰 오류 등). 다시 보내지 않는다 */
        FAILED
    }
}
