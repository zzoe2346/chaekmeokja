package com.chaekmeokja.action.application;

import java.util.List;

/**
 * 제안 저장·넘기기의 응답(spec "POST /sessions/{sessionId}/action-suggestions/finish"). 장부에 JSON으로 남았다가 같은 키의
 * 재전송에 그대로 나간다.
 *
 * @param actions 저장한 해보기, 자리 순. 넘기면 빈 목록
 */
public record FinishView(List<SavedAction> actions) {

	/** @param id 해보기 ID(ac_…) */
	public record SavedAction(String id, String content, String status) {
	}

}
