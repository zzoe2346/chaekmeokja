package com.chaekmeokja.user.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.user.AccountPurging;
import com.chaekmeokja.user.domain.DeviceRepository;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 지운 계정의 데이터를 완전히 지운다(SET-05, P-DATA-01).
 * <ol>
 * <li>{@code deleted_at}이 {@code account-purge-after}보다 오래된 계정을 지운 순으로 {@code batch-size}개씩 골라, 더 고를 것이 없을 때까지
 * 간다</li>
 * <li>계정마다 트랜잭션 하나: 사용자 행을 {@code FOR UPDATE SKIP LOCKED}로 잡고, {@link AccountPurging}을 내 데이터를 가진 모듈이
 * 지우게 한 뒤, 동의 기록·기기·사용자 행을 지운다</li>
 * <li>한 계정이 실패하면 그 계정만 되돌리고 예외 종류와 내부 ID만 남긴 뒤 다음 계정으로 간다. 실패한 계정은 세지 않고 그 뒤에서 더
 * 고르므로, 늘 실패하는 계정이 쌓여도 뒤 계정이 막히지 않는다. 실패한 계정은 다음 실행이 다시 고른다</li>
 * <li>{@code account-purge-within}을 넘긴 계정이 남아 있으면 ERROR 로그로 알린다</li>
 * </ol>
 * 바로 지우지 않고 {@code account-purge-after}를 기다리는 것은 열린 세션이 자동 종료되고(책 삭제 경로는 열린 세션이 있으면 멈춘다),
 * 나간 업로드 주소가 만료될 시간이다. 그래서 두 값보다 짧거나 기한 이상이면 서버가 뜨지 않는다.
 * <p>
 * 로그에는 이메일, 공개 사용자 ID, 문장을 남기지 않는다. 예외 메시지에는 행의 값이 들어 있을 수 있어 종류 이름만 남긴다.
 */
@Component
public class AccountPurger {

    private static final Logger log = LoggerFactory.getLogger(AccountPurger.class);

    private final UserRepository users;

    private final UserAgreementRepository agreements;

    private final DeviceRepository devices;

    private final ApplicationEventPublisher events;

    private final Duration after;

    private final Duration within;

    private final int batchSize;

    private final TransactionTemplate tx;

    private final Clock clock;

    AccountPurger(
            UserRepository users,
            UserAgreementRepository agreements,
            DeviceRepository devices,
            ApplicationEventPublisher events,
            PolicyProperties policies,
            AccountPurgeProperties properties,
            PlatformTransactionManager transactionManager,
            Clock clock) {
        this.users = users;
        this.agreements = agreements;
        this.devices = devices;
        this.events = events;
        this.after = policies.accountPurgeAfter();
        this.within = policies.accountPurgeWithin();
        this.batchSize = properties.batchSize();
        this.tx = new TransactionTemplate(transactionManager);
        this.clock = clock;
        check(policies);
    }

    /** 설정이 맞지 않으면 서버가 뜨지 않는다 */
    private static void check(PolicyProperties policies) {
        Duration after = policies.accountPurgeAfter();
        if (after.compareTo(policies.accountPurgeWithin()) >= 0) {
            throw new IllegalStateException("account-purge-after는 account-purge-within보다 짧아야 한다");
        }
        if (after.compareTo(policies.sessionAutoEndAfter()) < 0) {
            throw new IllegalStateException("account-purge-after는 session-auto-end-after 이상이어야 한다");
        }
        if (after.compareTo(policies.photoUploadUrlTtl()) < 0) {
            throw new IllegalStateException("account-purge-after는 photo-upload-url-ttl 이상이어야 한다");
        }
    }

    /** 한 번 돈다. 계정 하나가 실패해도 던지지 않는다 */
    public void purge() {
        Instant now = clock.instant();
        int leftBehind = 0; // 실패했거나 다른 서버가 잡고 있어 앞줄에 남은 계정. 다음 묶음은 그 뒤에서 고른다
        while (true) {
            // 지운 계정은 표에서 빠지므로, 남은 계정만큼만 건너뛰면 늘 다음 차례부터 고른다. 남은 계정만 남으면 빈 묶음이 와 끝난다
            List<Long> ids = users.findPurgeableIds(now.minus(after), batchSize, leftBehind);
            if (ids.isEmpty()) {
                break;
            }
            for (long id : ids) {
                if (purgeSafely(id) == Outcome.LEFT_BEHIND) {
                    leftBehind++;
                }
            }
        }
        long overdue = users.countDeletedBefore(now.minus(within));
        if (overdue > 0) {
            log.error("account purge overdue count={}", overdue);
        }
    }

    /**
     * 계정 하나를 한 트랜잭션에서 지운다. 실패하면 되돌리고 종류 이름만 남긴다. 늘 실패하는 계정이 앞줄을 차지해도 뒤 계정은 지워진다
     *
     * @return 지웠으면 {@link Outcome#PURGED}, 실패했거나 다른 서버가 잡고 있으면 {@link Outcome#LEFT_BEHIND}, 그사이 다른 서버가 지웠으면
     * {@link Outcome#GONE}
     */
    private Outcome purgeSafely(long id) {
        try {
            return tx.execute(status -> purgeOne(id));
        } catch (RuntimeException e) {
            log.warn(
                    "account purge failed userId={} error={} cause={}",
                    id,
                    e.getClass().getSimpleName(),
                    rootCause(e).getClass().getSimpleName());
            return Outcome.LEFT_BEHIND;
        }
    }

    private Outcome purgeOne(long id) {
        if (users.lockDeletedSkipLocked(id).isEmpty()) {
            // 다른 서버가 잡고 있으면 행이 앞줄에 남는다. 이미 지웠으면 표에서 빠졌으니 건너뛸 수에 넣지 않는다(넣으면 OFFSET이 밀려 뒤 계정을 놓친다)
            return users.existsById(id) ? Outcome.LEFT_BEHIND : Outcome.GONE;
        }
        events.publishEvent(new AccountPurging(id));
        agreements.deleteAllOfUser(id);
        devices.deleteAllOwned(id);
        users.deletePurged(id);
        return Outcome.PURGED;
    }

    /** 계정 하나를 지우려 한 결과. {@link #LEFT_BEHIND}만 고르기의 {@code OFFSET}에 더한다 */
    private enum Outcome {
        PURGED,
        LEFT_BEHIND,
        GONE
    }

    static Throwable rootCause(Throwable e) {
        Throwable cause = e;
        while (cause.getCause() != null && cause.getCause() != cause) {
            cause = cause.getCause();
        }
        return cause;
    }
}
