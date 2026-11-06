package com.chaekmeokja.user.application;

import java.time.Clock;
import java.util.Optional;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.user.UserAccount;
import com.chaekmeokja.user.UserAccounts;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserRepository;

import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
class UserAccountService implements UserAccounts {

	private final UserRepository users;

	private final PublicIdGenerator ids;

	private final PolicyProperties policies;

	private final Clock clock;

	UserAccountService(UserRepository users, PublicIdGenerator ids, PolicyProperties policies, Clock clock) {
		this.users = users;
		this.ids = ids;
		this.policies = policies;
		this.clock = clock;
	}

	@Override
	@Transactional
	public UserAccount register(String email) {
		return toAccount(users.save(User.register(ids.generate(IdPrefix.USER), email,
				policies.defaultReviewTime(), policies.defaultTimeZone(), clock.instant())));
	}

	@Override
	@Transactional(readOnly = true)
	public boolean notificationAsked(long userId) {
		return users.findActiveById(userId).map(User::notificationAsked).orElse(true);
	}

	@Override
	@Transactional(readOnly = true)
	public UserAccount get(long userId) {
		return users.findActiveById(userId).map(UserAccountService::toAccount)
			.orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
	}

	@Override
	@Transactional(readOnly = true)
	public Optional<UserAccount> find(long userId) {
		return users.findActiveById(userId).map(UserAccountService::toAccount);
	}

	@Override
	@Transactional(readOnly = true)
	public Optional<UserAccount> findByPublicId(String publicId) {
		return users.findActiveByPublicId(publicId).map(UserAccountService::toAccount);
	}

	@Override
	@Transactional(readOnly = true)
	public boolean isActive(String publicId) {
		return users.existsActiveByPublicId(publicId);
	}

	private static UserAccount toAccount(User user) {
		return new UserAccount(user.id(), user.publicId(), user.emailMasked());
	}

}
