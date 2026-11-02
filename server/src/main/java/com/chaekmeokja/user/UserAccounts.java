package com.chaekmeokja.user;

import java.util.Optional;

/**
 * 다른 모듈이 계정을 만들고 찾는 공개 인터페이스. auth가 첫 로그인 때 계정을 만든다.
 * <p>
 * 호출한 쪽의 트랜잭션에 함께 묶인다. auth는 공급자 연결 저장이 실패하면 만든 계정도 함께 되돌린다.
 */
public interface UserAccounts {

	/** 새 계정. 이메일은 공급자가 주지 않으면 {@code null}이다(P-AUTH-02) */
	UserAccount register(String email);

	UserAccount get(long userId);

	/** 액세스 토큰의 사용자 ID(us_…)로 찾는다. 없으면 빈 값 */
	Optional<UserAccount> findByPublicId(String publicId);

}
