package com.chaekmeokja.user.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.common.id.IdPrefix;
import com.chaekmeokja.common.id.PublicIdGenerator;
import com.chaekmeokja.user.ReminderProfile;
import com.chaekmeokja.user.UserAccount;
import com.chaekmeokja.user.UserAccounts;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.time.DateTimeException;
import java.time.LocalTime;
import java.time.ZoneId;
import java.util.List;
import java.util.Optional;
import org.springframework.data.domain.Limit;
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
        return toAccount(users.save(User.register(
                ids.generate(IdPrefix.USER),
                email,
                policies.defaultReviewTime(),
                policies.defaultTimeZone(),
                clock.instant())));
    }

    @Override
    @Transactional(readOnly = true)
    public boolean notificationAsked(long userId) {
        return users.findActiveById(userId).map(User::notificationAsked).orElse(true);
    }

    @Override
    @Transactional(readOnly = true)
    public UserAccount get(long userId) {
        return users.findActiveById(userId)
                .map(UserAccountService::toAccount)
                .orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
    }

    @Override
    @Transactional
    public UserAccount attachEmail(long userId, String email) {
        User user = users.findActiveById(userId).orElseThrow(() -> new BusinessException(ErrorCode.NOT_FOUND));
        user.attachEmail(email, clock.instant());
        return toAccount(user);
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
    public long requireId(String publicId) {
        return users.findActiveByPublicId(publicId)
                .map(User::id)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
    }

    @Override
    @Transactional(readOnly = true)
    public boolean isActive(String publicId) {
        return users.existsActiveByPublicId(publicId);
    }

    @Override
    @Transactional(readOnly = true)
    public List<ReminderProfile> reminderProfiles(long afterUserId, int limit) {
        return users.findActiveAfter(afterUserId, Limit.of(limit)).stream()
                .map(this::profile)
                .toList();
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<ReminderProfile> reminderProfile(long userId) {
        return users.findActiveById(userId).map(this::profile);
    }

    /**
     * 비어 있는 시간대·알림 시각은 설정의 처음 값으로 본다. 저장된 시간대를 JDK가 모르면(설정 API가 막지만, JDK 갱신으로 빠진 값 등)
     * 처음 값으로 본다. 한 사람의 값 때문에 묶음 전체가 실패해 뒤의 사용자가 모두 빠지지 않게 한다
     */
    private ReminderProfile profile(User user) {
        ZoneId zone = zoneOrDefault(user.timeZone());
        LocalTime notifyAt = user.reviewNotifyAt() == null ? policies.defaultReviewTime() : user.reviewNotifyAt();
        return new ReminderProfile(user.id(), zone, user.reviewEnabled(), notifyAt, user.hidePreview());
    }

    private ZoneId zoneOrDefault(String timeZone) {
        if (timeZone == null) {
            return policies.defaultTimeZone();
        }
        try {
            return ZoneId.of(timeZone);
        } catch (DateTimeException e) {
            return policies.defaultTimeZone();
        }
    }

    private static UserAccount toAccount(User user) {
        return new UserAccount(user.id(), user.publicId(), user.emailMasked());
    }
}
