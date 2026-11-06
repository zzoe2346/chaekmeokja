package com.chaekmeokja.library.application;

import java.time.Instant;

/**
 * 서재 홈의 정리할 독서 한 줄. 되짚어 보기({@link PendingReview})와 해보기({@link PendingSuggestion}) 두 가지다.
 */
public sealed interface PendingLine permits PendingReview, PendingSuggestion {

	/** 세션이 끝난 시각. 두 줄을 이 시각 최근 순으로 섞는다 */
	Instant endedAt();

}
