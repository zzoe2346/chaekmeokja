package com.chaekmeokja.user.application;

import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.LinkedProviders;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.time.format.DateTimeParseException;
import java.time.format.ResolverStyle;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code GET /me}, {@code PATCH /me/settings}, {@code POST /me/agreements}.
 */
@Service
public class MeService {

    /** 24시간, 두 자리씩. {@code 24:00}·{@code 0830}·{@code 8:30}은 받지 않는다 */
    private static final DateTimeFormatter REVIEW_TIME =
            DateTimeFormatter.ofPattern("HH:mm").withResolverStyle(ResolverStyle.STRICT);

    private final UserRepository users;

    private final UserAgreementRepository agreements;

    private final LinkedProviders linkedProviders;

    private final PolicyProperties policies;

    private final Clock clock;

    MeService(
            UserRepository users,
            UserAgreementRepository agreements,
            LinkedProviders linkedProviders,
            PolicyProperties policies,
            Clock clock) {
        this.users = users;
        this.agreements = agreements;
        this.linkedProviders = linkedProviders;
        this.policies = policies;
        this.clock = clock;
    }

    /**
     * @param userPublicId 액세스 토큰의 sub
     * @throws BusinessException 토큰은 맞는데 계정이 없으면 401 UNAUTHORIZED(다시 로그인하게)
     */
    @Transactional(readOnly = true)
    public Me find(String userPublicId) {
        User user = users.findActiveByPublicId(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        return me(user);
    }

    /**
     * 보낸 칸만 바꾼다. 하나라도 틀리면 아무것도 바꾸지 않고 422 VALIDATION_FAILED.
     * 사용자 행을 잠그고 고쳐서, 서로 다른 칸을 바꾼 동시 요청이 모두 반영된다.
     */
    @Transactional
    public Me changeSettings(String userPublicId, SettingsChange change) {
        Map<String, String> invalid = new LinkedHashMap<>();
        LocalTime reviewTime = change.reviewTime() == null ? null : parseReviewTime(change.reviewTime(), invalid);
        ZoneId timeZone = change.timeZone() == null ? null : parseTimeZone(change.timeZone(), invalid);
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        User user = users.findActiveByPublicIdForUpdate(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        user.changeSettings(
                change.reviewEnabled(),
                reviewTime,
                timeZone,
                change.hidePreview(),
                change.notificationAsked(),
                clock.instant());
        return me(user);
    }

    /** 트랜잭션 안에서 부른다 */
    Me me(User user) {
        Agreements latest = agreements
                .findFirstByUserIdOrderByIdDesc(user.id())
                .map(Agreements::from)
                .orElse(null);
        return new Me(user, linkedProviders.of(user.id()), latest);
    }

    /** 분이 알림 시각 단위의 배수가 아니면 맞추어 주지 않고 거절한다 */
    private LocalTime parseReviewTime(String value, Map<String, String> invalid) {
        int step = policies.reviewTimeStepMinutes();
        try {
            LocalTime time = LocalTime.parse(value, REVIEW_TIME);
            if (time.getMinute() % step == 0) {
                return time;
            }
        } catch (DateTimeParseException e) {
            // 아래에서 같은 안내를 준다
        }
        invalid.put("reviewTime", "알림 시각은 " + step + "분 단위로 골라 주세요");
        return null;
    }

    /** IANA 이름만 받는다({@code +09:00} 같은 오프셋은 받지 않는다) */
    private static ZoneId parseTimeZone(String value, Map<String, String> invalid) {
        if (ZoneId.getAvailableZoneIds().contains(value)) {
            return ZoneId.of(value);
        }
        invalid.put("timeZone", "알 수 없는 시간대예요");
        return null;
    }
}
