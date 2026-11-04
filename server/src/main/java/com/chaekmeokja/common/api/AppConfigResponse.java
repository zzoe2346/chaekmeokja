package com.chaekmeokja.common.api;

import com.chaekmeokja.common.config.AppVersionProperties;
import com.chaekmeokja.common.config.PolicyProperties;

/**
 * {@code GET /app-config} 응답. 설정 record를 그대로 내보내지 않고 옮겨 담아, 설정 이름을 바꿔도 API가 흔들리지 않게 한다.
 */
public record AppConfigResponse(String minSupportedVersion, String latestVersion, String updateMessage,
		Policies policies) {

	public record Policies(int maxPhotosPerSession, double thumbnailSeconds, int maxActionSuggestions,
			int maxRegenerations, int manualTextMaxLength, int actionContentMaxLength, int actionRestoreSeconds,
			int reviewPollMs, int localPhotoCacheDays, int localPhotoCacheMB, int reviewTimeStepMinutes) {
	}

	static AppConfigResponse from(AppVersionProperties app, PolicyProperties p) {
		return new AppConfigResponse(app.minSupportedVersion(), app.latestVersion(), app.updateMessage(),
				new Policies(p.maxPhotosPerSession(), p.thumbnailSeconds(), p.maxActionSuggestions(),
						p.maxRegenerations(), p.manualTextMaxLength(), p.actionContentMaxLength(),
						p.actionRestoreSeconds(), p.reviewPollMs(), p.localPhotoCacheDays(), p.localPhotoCacheMb(),
						p.reviewTimeStepMinutes()));
	}

}
