package com.chaekmeokja.user.api;

import com.chaekmeokja.user.application.DeviceService;
import jakarta.validation.Valid;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 이 기기의 푸시 토큰. 로그인이 필요하다. 앱은 로그아웃 중 해제의 404를 무시한다.
 */
@RestController
@RequestMapping("/me/devices")
class DeviceController {

    private final DeviceService deviceService;

    DeviceController(DeviceService deviceService) {
        this.deviceService = deviceService;
    }

    @PutMapping("/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void register(Principal principal, @PathVariable String deviceId, @Valid @RequestBody DeviceRequest request) {
        deviceService.register(
                principal.getName(), deviceId, request.platform(), request.pushToken(), request.appVersion());
    }

    @DeleteMapping("/{deviceId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void unregister(Principal principal, @PathVariable String deviceId) {
        deviceService.unregister(principal.getName(), deviceId);
    }
}
