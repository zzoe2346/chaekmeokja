package com.chaekmeokja.user.application;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.LinkedProviders;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code GET /me}(docs/dev/api/settings.md).
 */
@Service
public class MeService {

	private final UserRepository users;

	private final LinkedProviders linkedProviders;

	private final UserAgreementRepository agreements;

	MeService(UserRepository users, LinkedProviders linkedProviders, UserAgreementRepository agreements) {
		this.users = users;
		this.linkedProviders = linkedProviders;
		this.agreements = agreements;
	}

	/**
	 * @param userPublicId 액세스 토큰의 sub
	 * @throws BusinessException 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게)
	 */
	@Transactional(readOnly = true)
	public Me find(String userPublicId) {
		User user = users.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
		Agreement latest = agreements.findFirstByUserIdOrderByIdDesc(user.id()).map(Agreement::of).orElse(null);
		return new Me(user, linkedProviders.of(user.id()), latest);
	}

}
