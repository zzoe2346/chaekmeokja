package com.chaekmeokja.action;

import java.util.List;

/**
 * 다른 모듈이 쓰는 해보기(spec "다른 모듈에 채우는 것"). 사용자·책은 내부 ID로 받는다.
 */
public interface Actions {

	/** 상태가 {@code generated}인 세션, 처음 만든 시각 최근 순으로 최대 {@code limit}개 */
	List<PendingAction> pending(long userId, int limit);

	/** 상태가 {@code generated}인 세션 수 */
	long pendingCount(long userId);

	/** 그 책의 저장한 해보기({@code todo}·{@code done}) 수, 지운 것 빼고(LIB-04 {@code actionCount}) */
	int countForBook(long userId, long bookId);

}
