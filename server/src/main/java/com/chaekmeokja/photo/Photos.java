package com.chaekmeokja.photo;

import java.util.List;

/**
 * 다른 모듈이 사진을 읽는 공개 인터페이스. review가 되짚어 보기에서 세션의 사진을 읽는다.
 */
public interface Photos {

	/** 그 세션의 살아 있는(다시 찍기로 바뀌지 않은) 사진을 {@code shotOrder} 순으로 */
	List<PhotoRef> forSession(long sessionId);

}
