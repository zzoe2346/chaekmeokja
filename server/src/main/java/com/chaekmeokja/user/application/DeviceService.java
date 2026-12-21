package com.chaekmeokja.user.application;

import com.chaekmeokja.common.error.BusinessException;
import com.chaekmeokja.common.error.ErrorCode;
import com.chaekmeokja.user.Devices;
import com.chaekmeokja.user.PushTarget;
import com.chaekmeokja.user.domain.DeviceRepository;
import com.chaekmeokja.user.domain.User;
import com.chaekmeokja.user.domain.UserRepository;
import java.time.Clock;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * 이 기기의 푸시 토큰 등록·해제({@code PUT}·{@code DELETE /me/devices/{deviceId}}, RVW-01 등록, SET-04).
 * 푸시를 보내는 것은 reminder다.
 */
@Service
public class DeviceService implements Devices {

    /** 8-4-4-4-12 16진수. {@link java.util.UUID#fromString}은 {@code 1-1-1-1-1}도 받아서 쓰지 않는다 */
    private static final Pattern UUID_FORM =
            Pattern.compile("[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}");

    private final DeviceRepository devices;

    private final UserRepository users;

    private final Clock clock;

    DeviceService(DeviceRepository devices, UserRepository users, Clock clock) {
        this.devices = devices;
        this.users = users;
        this.clock = clock;
    }

    /** 새로 만들어도, 덮어써도, 다른 계정에서 옮겨 와도 같은 결과(204) */
    @Transactional
    public void register(String userPublicId, String deviceId, String platform, String pushToken, String appVersion) {
        String id = normalize(deviceId);
        devices.upsert(id, user(userPublicId).id(), platform, pushToken, appVersion, clock.instant());
    }

    /**
     * @throws BusinessException 등록하지 않았거나 이미 해제했거나 다른 계정의 기기면 404 NOT_FOUND(있는지 알려 주지 않는다)
     */
    @Transactional
    public void unregister(String userPublicId, String deviceId) {
        if (devices.deleteOwned(normalize(deviceId), user(userPublicId).id()) == 0) {
            throw new BusinessException(ErrorCode.NOT_FOUND);
        }
    }

    @Override
    @Transactional(readOnly = true)
    public List<PushTarget> pushTargets(long userId) {
        return devices.findByUserId(userId).stream()
                .map(d -> new PushTarget(d.id(), d.pushToken()))
                .toList();
    }

    @Override
    @Transactional
    public void remove(String deviceId, String pushToken) {
        devices.deleteWithToken(deviceId, pushToken);
    }

    /** 앱마다 대소문자가 달라도 같은 기기로 보게 소문자로 맞춘다(iOS identifierForVendor는 대문자) */
    private static String normalize(String deviceId) {
        if (!UUID_FORM.matcher(deviceId).matches()) {
            throw new BusinessException(
                    ErrorCode.VALIDATION_FAILED, Map.of("fields", Map.of("deviceId", "기기 ID는 UUID여야 해요")));
        }
        return deviceId.toLowerCase(Locale.ROOT);
    }

    /** 사용자 행을 잠근다. 계정 삭제와 줄을 서서, 삭제와 겹친 등록이 지운 계정에 기기를 남기지 않는다 */
    private User user(String userPublicId) {
        return users.findActiveByPublicIdForUpdate(userPublicId)
                .orElseThrow(() -> new BusinessException(ErrorCode.UNAUTHORIZED));
    }
}
