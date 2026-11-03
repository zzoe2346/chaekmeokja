package com.chaekmeokja.user.domain;

import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

public interface UserAgreementRepository extends JpaRepository<UserAgreement, Long> {

	/** 가장 최근 기록 */
	Optional<UserAgreement> findFirstByUserIdOrderByIdDesc(Long userId);

}
