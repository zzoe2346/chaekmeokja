package com.chaekmeokja.user;

import java.util.List;

/**
 * 다른 모듈이 푸시를 받을 기기를 읽는 공개 인터페이스. reminder가 복습 푸시를 보낼 때 쓴다(RVW-01).
 */
public interface Devices {

	/** 그 계정에 등록된 기기, 등록 순서는 정하지 않는다. 없으면 빈 목록 */
	List<PushTarget> pushTargets(long userId);

}
