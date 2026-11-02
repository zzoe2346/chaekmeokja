package com.chaekmeokja.auth.domain;

import java.util.List;
import java.util.Optional;

import org.springframework.data.jpa.repository.JpaRepository;

public interface AuthProviderRepository extends JpaRepository<AuthProvider, Long> {

	Optional<AuthProvider> findByProviderAndProviderUserId(String provider, String providerUserId);

	List<AuthProvider> findByUserIdOrderByIdAsc(Long userId);

}
