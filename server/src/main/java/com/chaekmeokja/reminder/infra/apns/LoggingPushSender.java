package com.chaekmeokja.reminder.infra.apns;

import com.chaekmeokja.reminder.application.PushMessage;
import com.chaekmeokja.reminder.application.PushSender;
import com.chaekmeokja.user.PushTarget;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

/**
 * APNs 키가 없을 때(로컬, 키 없는 환경) 대신 쓰는 발송기. 실제로 보내지 않고 기기마다 보낸 것으로 본다.
 * 로그에는 {@code reviewId}와 기기 수만 남긴다.
 */
class LoggingPushSender implements PushSender {

    private static final Logger log = LoggerFactory.getLogger(LoggingPushSender.class);

    @Override
    public List<DeviceResult> send(PushMessage message, List<PushTarget> targets) {
        log.info("APNs 키 없음, 보내지 않음 reviewId={} devices={}", message.reviewPublicId(), targets.size());
        return targets.stream()
                .map(t -> new DeviceResult(t.deviceId(), Outcome.SENT))
                .toList();
    }
}
