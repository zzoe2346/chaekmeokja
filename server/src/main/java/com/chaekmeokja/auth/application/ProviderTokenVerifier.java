package com.chaekmeokja.auth.application;

/**
 * 공급자 토큰 검증. 공급자마다 하나씩 빈으로 둔다. 이 단계는 애플만 있다(docs/work/2026-10-30-auth/spec.md "단계").
 * 카카오·구글·네이버는 그 공급자를 붙이는 단계에서 이 인터페이스를 구현해 더한다.
 */
public interface ProviderTokenVerifier {

	/** 경로의 {@code {provider}} 값. 예: {@code apple} */
	String provider();

	/**
	 * 공급자에 물어 토큰이 맞는지 확인한다. 트랜잭션 밖에서 부른다(외부 HTTP 호출이 있다).
	 *
	 * @throws com.chaekmeokja.common.error.BusinessException 검증 실패는 401 PROVIDER_TOKEN_INVALID, 필수 값이 없으면
	 * 422 VALIDATION_FAILED
	 */
	VerifiedIdentity verify(ProviderCredentials credentials);

}
