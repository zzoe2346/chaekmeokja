package com.chaekmeokja.reminder.application;

import java.util.List;

import com.chaekmeokja.user.PushTarget;

/** 기기들에 푸시를 보낸다. 실제는 APNs({@code infra/apns}). 트랜잭션 밖에서 부른다 */
public interface PushSender {

	/** 기기마다 결과 하나. 순서는 {@code targets}와 같다. 던지지 않는다 */
	List<DeviceResult> send(PushMessage message, List<PushTarget> targets);

	/** 기기 하나의 결과 */
	record DeviceResult(String deviceId, Outcome outcome) {
	}

	enum Outcome {

		/** 애플이 받았다(200) */
		SENT,
		/** 그 밖 */
		FAILED

	}

}
