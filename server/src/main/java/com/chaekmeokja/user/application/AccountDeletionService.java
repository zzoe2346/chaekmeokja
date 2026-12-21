package com.chaekmeokja.user.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.DisconnectedProviders;
import com.chaekmeokja.user.LinkedProviders;
import com.chaekmeokja.user.domain.AccountDeletionReason;
import com.chaekmeokja.user.domain.AccountDeletionReasonRepository;
import com.chaekmeokja.user.domain.DeviceRepository;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * 계정 삭제({@code DELETE /me}, SET-05, P-DATA-01). 요청 때 할 일을 한 트랜잭션에서 모두 하거나 하나도 하지 않는다.
 * <ul>
 * <li>user: 사용자 행에 지운 시각을 찍고 이메일을 지운다. 그 계정의 기기를 지운다. 사유를 사용자 ID 없이 남긴다</li>
 * <li>auth({@link LinkedProviders#disconnect}): 리프레시 토큰을 모두 폐기하고(account_deleted) 공급자 연결을 지운다</li>
 * </ul>
 * 커밋한 뒤, 202를 돌려주기 전에 애플 토큰 해지를 한 번 부른다. 실패해도 삭제는 그대로이고 202다(D01).
 * 외부 호출을 트랜잭션 밖에 두어, 애플이 느려도 사용자 행·토큰 잠금을 오래 잡지 않는다.
 * 그 뒤 액세스 토큰은 보안 설정이 계정을 확인해 막고(401), 같은 공급자로 다시 로그인하면 새 계정이다(D02).
 * 사진·문장의 완전 삭제는 그 데이터를 가진 모듈이 지운 시각이 찍힌 계정을 찾아 한다.
 */
@Service
public class AccountDeletionService {

    static final Set<String> REASON_CODES = Set.of("not_using", "missing_feature", "privacy", "hard_to_use", "other");

    private final UserRepository users;

    private final DeviceRepository devices;

    private final AccountDeletionReasonRepository reasons;

    private final LinkedProviders linkedProviders;

    private final PolicyProperties policies;

    private final TransactionTemplate tx;

    private final Clock clock;

    AccountDeletionService(
            UserRepository users,
            DeviceRepository devices,
            AccountDeletionReasonRepository reasons,
            LinkedProviders linkedProviders,
            PolicyProperties policies,
            PlatformTransactionManager transactionManager,
            Clock clock) {
        this.users = users;
        this.devices = devices;
        this.reasons = reasons;
        this.linkedProviders = linkedProviders;
        this.policies = policies;
        // READ COMMITTED에 기댄다: auth가 토큰 잠금을 잡은 뒤의 "모두 폐기"가 그사이 커밋된 갱신의 새 토큰까지 봐야 한다
        this.tx = new TransactionTemplate(transactionManager);
        this.tx.setIsolationLevel(TransactionDefinition.ISOLATION_READ_COMMITTED);
        this.clock = clock;
    }

    /** 지울 때 받은 사유. 둘 다 선택이다 */
    public record Reason(String code, String text) {}

    /**
     * @param confirm 정확히 {@code "DELETE"}. 아니면 지우지 않고 422 VALIDATION_FAILED
     * @param reason 없으면 사유를 남기지 않는다
     */
    public void delete(String userPublicId, String confirm, Reason reason) {
        validate(confirm, reason);
        DisconnectedProviders disconnected = tx.execute(status -> deleteInTransaction(userPublicId, reason));
        linkedProviders.revokeAtProviders(disconnected);
    }

    private DisconnectedProviders deleteInTransaction(String userPublicId, Reason reason) {
        // 같은 계정의 설정 변경·삭제와 줄을 선다
        User user = users.findActiveByPublicIdForUpdate(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        Instant now = clock.instant();
        // 아래 일괄 삭제·폐기는 영속성 컨텍스트를 비우므로(clearAutomatically) 엔티티 변경을 먼저 한다. 비우기 전에 flush된다
        user.markDeleted(now);
        if (reason != null) {
            reasons.save(AccountDeletionReason.of(
                    reason.code(), reason.text(), now.atOffset(ZoneOffset.UTC).toLocalDate()));
        }
        devices.deleteAllOwned(user.id());
        return linkedProviders.disconnect(user.id());
    }

    private void validate(String confirm, Reason reason) {
        Map<String, String> invalid = new LinkedHashMap<>();
        if (!"DELETE".equals(confirm)) {
            invalid.put("confirm", "삭제하려면 DELETE를 보내 주세요");
        }
        if (reason != null) {
            if (reason.code() == null || !REASON_CODES.contains(reason.code())) {
                invalid.put("reason.code", "고를 수 있는 사유가 아니에요");
            }
            int max = policies.deletionReasonMaxLength();
            // 한글 한 글자를 1자로 센다(UTF-16 길이가 아니라 코드 포인트)
            if (reason.text() != null
                    && reason.text().codePointCount(0, reason.text().length()) > max) {
                invalid.put("reason.text", max + "자까지 쓸 수 있어요");
            }
        }
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
    }
}
