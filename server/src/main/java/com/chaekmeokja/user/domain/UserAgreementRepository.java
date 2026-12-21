package com.chaekmeokja.user.domain;

import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface UserAgreementRepository extends JpaRepository<UserAgreement, Long> {

    /** 가장 최근 기록 */
    Optional<UserAgreement> findFirstByUserIdOrderByIdDesc(Long userId);

    /** 계정 완전 삭제(P-DATA-01) 때 그 계정의 동의 기록을 지운다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM user_agreements WHERE user_id = :userId", nativeQuery = true)
    int deleteAllOfUser(long userId);
}
