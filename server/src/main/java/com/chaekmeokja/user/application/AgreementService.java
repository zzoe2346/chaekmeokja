package com.chaekmeokja.user.application;

import com.chaekmeokja.common.config.AppVersionProperties;
import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserAgreement;
import com.chaekmeokja.user.domain.UserAgreementRepository;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.util.LinkedHashMap;
import java.util.Map;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 첫 가입 때 약관·개인정보 처리방침 동의를 남긴다({@code POST /me/agreements}, AUTH-04). 서버는 다른 API를 막지 않는다.
 * 앱이 이 화면을 지나야 서재로 간다.
 */
@Service
public class AgreementService {

    private final UserRepository users;

    private final UserAgreementRepository agreements;

    private final AppVersionProperties app;

    private final Clock clock;

    AgreementService(UserRepository users, UserAgreementRepository agreements, AppVersionProperties app, Clock clock) {
        this.users = users;
        this.agreements = agreements;
        this.app = app;
        this.clock = clock;
    }

    /**
     * 두 버전은 서버 설정의 지금 버전과 같아야 한다(앱은 다르면 {@code /app-config}를 다시 받는다). 틀리면 아무것도 남기지 않고
     * 422 VALIDATION_FAILED.
     */
    @Transactional
    public Agreements confirm(String userPublicId, String termsVersion, String privacyVersion) {
        Map<String, String> invalid = new LinkedHashMap<>();
        if (!app.termsVersion().equals(termsVersion)) {
            invalid.put("termsVersion", "약관이 바뀌었어요. 다시 확인해 주세요");
        }
        if (!app.privacyVersion().equals(privacyVersion)) {
            invalid.put("privacyVersion", "개인정보 처리방침이 바뀌었어요. 다시 확인해 주세요");
        }
        if (!invalid.isEmpty()) {
            throw new BusinessException(ErrorCode.VALIDATION_FAILED, Map.of("fields", invalid));
        }
        // 사용자 행을 잠근다. 계정 삭제와 줄을 서서, 삭제와 겹친 확인이 지운 계정에 기록을 남기지 않는다
        User user = users.findActiveByPublicIdForUpdate(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
        return Agreements.from(
                agreements.save(UserAgreement.record(user.id(), termsVersion, privacyVersion, clock.instant())));
    }
}
