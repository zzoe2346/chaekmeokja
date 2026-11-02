package com.chaekmeokja.user;

import java.util.List;

/**
 * 계정에 연결된 로그인 공급자. 공급자 연결은 auth가 가지고 있어 auth가 구현한다.
 * <p>
 * user가 auth를 직접 부르면 auth → user(계정 만들기)와 함께 순환이 생겨서, user는 이 인터페이스만 알고 auth가 구현한다.
 */
public interface LinkedProviders {

	/** 연결한 순서대로. 예: {@code ["apple"]} */
	List<String> of(long userId);

}
