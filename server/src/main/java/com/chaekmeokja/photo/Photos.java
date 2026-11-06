package com.chaekmeokja.photo;

import java.util.Collection;
import java.util.List;
import java.util.Optional;

/**
 * 다른 모듈이 사진을 읽는 공개 인터페이스. review가 되짚어 보기에서 세션의 사진을 읽는다.
 */
public interface Photos {

	/** 그 세션의 살아 있는(다시 찍기로 바뀌지 않은) 사진을 {@code shotOrder} 순으로 */
	List<PhotoRef> forSession(long sessionId);

	/** 그 세션들의 살아 있는 사진 */
	List<PhotoRef> forSessions(Collection<Long> sessionIds);

	/** 그 사용자의 사진(ph_…). 없거나 남의 사진이면 빈 값. 다시 찍기로 바뀐 사진도 준다({@code status: replaced}) */
	Optional<PhotoRef> find(long userId, String photoPublicId);

	/**
	 * 쪽수를 고치거나({@code null}이면) 지운다(CAP-06). 부른 쪽 트랜잭션에서 사진 행을 바꾼다. 범위 검사는 부른 쪽이 한다(1~9999).
	 *
	 * @throws com.chaekmeokja.common.error.BusinessException 없거나 남의 사진이면 404 NOT_FOUND
	 */
	void changePageNumber(long userId, String photoPublicId, Integer pageNumber);

}
