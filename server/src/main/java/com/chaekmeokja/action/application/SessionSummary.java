package com.chaekmeokja.action.application;

import java.util.List;

/**
 * 오늘의 독서 요약(ACT-05·06, spec "GET /sessions/{sessionId}/summary").
 *
 * @param readSeconds 세션의 읽은 시간(초)
 * @param photoCount 세션의 사진 수
 * @param savedCount 이 세션의 {@code confirmed} 문장 수, 지운 것 빼고
 * @param actions 이 세션의 저장한 해보기({@code todo}·{@code done}), 자리 순, 지운 것 빼고
 * @param askNotification 처음 문장을 남긴 세션이고 아직 알림 시간을 묻지 않았으면 {@code true}
 */
public record SessionSummary(Long readSeconds, int photoCount, int savedCount, List<Item> actions,
		boolean askNotification) {

	/** @param id 해보기 ID(ac_…) */
	public record Item(String id, String content) {
	}

}
