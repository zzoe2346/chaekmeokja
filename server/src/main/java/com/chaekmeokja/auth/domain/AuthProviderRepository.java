package com.chaekmeokja.auth.domain;

import java.util.List;
import java.util.Optional;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface AuthProviderRepository extends JpaRepository<AuthProvider, Long> {

    Optional<AuthProvider> findByProviderAndProviderUserId(String provider, String providerUserId);

    List<AuthProvider> findByUserIdOrderByIdAsc(Long userId);

    /** 계정 완전 삭제(P-DATA-01) 때 남은 공급자 연결을 지운다. 보통은 계정 삭제 요청 때 이미 지워져 0이다 */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "DELETE FROM auth_providers WHERE user_id = :userId", nativeQuery = true)
    int deleteAllOfUser(long userId);
}
