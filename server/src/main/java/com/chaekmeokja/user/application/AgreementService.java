package com.chaekmeokja.user.application;

import java.time.Clock;
import java.time.temporal.ChronoUnit;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserAgreement;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code POST /me/agreements}(AUTH-04, docs/dev/api/settings.md). 서버는 기록만 하고 다른 API를 막지 않는다.
 * 확인 여부와 버전 칸은 요청 검증(422)이 먼저 막는다.
 */
@Service
public class AgreementService {

	private final UserRepository users;

	private final UserAgreementRepository agreements;

	private final Clock clock;

	AgreementService(UserRepository users, UserAgreementRepository agreements, Clock clock) {
		this.users = users;
		this.agreements = agreements;
		this.clock = clock;
	}

	/**
	 * 서버 시각을 확인 시각으로 남긴다. 초 단위로 자른다(응답은 {@code 2026-11-02T00:03:05Z} 모양, 검토표 해석 12).
	 *
	 * @param userPublicId 액세스 토큰의 sub
	 */
	@Transactional
	public Agreement confirm(String userPublicId, String termsVersion, String privacyVersion) {
		User user = users.findByPublicId(userPublicId)
			.orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
		return Agreement.of(agreements.save(UserAgreement.confirm(user.id(), termsVersion, privacyVersion,
				clock.instant().truncatedTo(ChronoUnit.SECONDS))));
	}

}
