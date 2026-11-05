package com.chaekmeokja.session;

import java.util.Optional;

/**
 * 다른 모듈이 세션을 읽는 공개 인터페이스. library가 서재 홈의 열린 세션을 읽는다.
 * 사용자는 내부 ID로 받는다. 부른 쪽의 트랜잭션에 함께 묶이고, 먼저 그 사용자의 만료 세션을 닫으므로(SES-04)
 * 읽기 전용 트랜잭션 안에서 부르지 않는다.
 */
public interface Sessions {

	/** 열린 세션. 없거나 시작 후 {@code session-auto-end-after}가 지났으면 빈 값 */
	Optional<OpenSession> openSession(long userId);

}
