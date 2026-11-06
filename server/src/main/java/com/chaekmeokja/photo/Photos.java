package com.chaekmeokja.photo;

import java.util.List;
import java.util.Optional;

/**
 * 다른 모듈이 사진을 읽는 공개 인터페이스. review가 되짚어 보기에서 세션의 사진을 읽는다.
 */
public interface Photos {

	/** 그 세션의 살아 있는(다시 찍기로 바뀌지 않은) 사진을 {@code shotOrder} 순으로 */
	List<PhotoRef> forSession(long sessionId);

	/** 그 사용자의 사진(ph_…). 없거나 남의 사진이면 빈 값. 다시 찍기로 바뀐 사진도 준다({@code status: replaced}) */
	Optional<PhotoRef> find(long userId, String photoPublicId);

}
