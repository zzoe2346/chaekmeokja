package com.chaekmeokja.user.application;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;

import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserAgreement;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;

import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;

class AgreementServiceTest {

	@Test
	@DisplayName("AUTH-04 확인 시각은 서버 시각을 초 단위로 자른 값(응답이 ...:05Z 모양이 되게)")
	void truncatesToSeconds() {
		UserRepository users = mock(UserRepository.class);
		UserAgreementRepository agreements = mock(UserAgreementRepository.class);
		User user = mock(User.class);
		when(user.id()).thenReturn(1L);
		when(users.findByPublicId("us_x")).thenReturn(Optional.of(user));
		when(agreements.save(any(UserAgreement.class))).thenAnswer(call -> call.getArgument(0));
		Clock clock = Clock.fixed(Instant.parse("2026-11-02T00:03:05.987654321Z"), ZoneOffset.UTC);

		Agreement saved = new AgreementService(users, agreements, clock).confirm("us_x", "2026-10-01", "2026-10-15");

		assertThat(saved.ageConfirmedAt()).isEqualTo(Instant.parse("2026-11-02T00:03:05Z"));
	}

}
