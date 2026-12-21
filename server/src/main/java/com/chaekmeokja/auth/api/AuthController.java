package com.chaekmeokja.auth.api;

import com.chaekmeokja.auth.application.LoginService;
import com.chaekmeokja.auth.application.ProviderCredentials;
import com.chaekmeokja.auth.application.TokenRefreshService;
import com.chaekmeokja.common.web.PublicApi;
import jakarta.validation.Valid;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * 인증 API.
 */
@RestController
@RequestMapping("/auth")
class AuthController {

    private final LoginService loginService;

    private final TokenRefreshService refreshService;

    AuthController(LoginService loginService, TokenRefreshService refreshService) {
        this.loginService = loginService;
        this.refreshService = refreshService;
    }

    /** 손님으로 시작한다. 본문 없음. 공급자 없는 새 계정과 토큰(providers 빈 배열, isNewUser true) */
    @PublicApi
    @PostMapping("/guest")
    LoginResponse guest() {
        return LoginResponse.from(loginService.guest());
    }

    @PublicApi
    @PostMapping("/{provider}/login")
    LoginResponse login(@PathVariable String provider, @Valid @RequestBody LoginRequest request) {
        return LoginResponse.from(loginService.login(
                provider, new ProviderCredentials(request.token(), request.authorizationCode(), request.nonce())));
    }

    /**
     * 로그인이 필요하다. 손님 계정에 공급자를 붙인다. 응답은 로그인과 같다. {@code user.id}가 부른 계정과 다르면 이미 있던 그 공급자
     * 계정으로 로그인한 것이다(손님 데이터는 옮기지 않는다)
     */
    @PostMapping("/{provider}/link")
    LoginResponse link(Principal principal, @PathVariable String provider, @Valid @RequestBody LoginRequest request) {
        return LoginResponse.from(loginService.link(
                principal.getName(),
                provider,
                new ProviderCredentials(request.token(), request.authorizationCode(), request.nonce())));
    }

    @PublicApi
    @PostMapping("/refresh")
    RefreshResponse refresh(@Valid @RequestBody RefreshTokenRequest request) {
        return RefreshResponse.from(refreshService.refresh(request.refreshToken()));
    }

    /** 로그인이 필요하다. 그 기기의 리프레시 토큰만 끊는다 */
    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    void logout(Principal principal, @Valid @RequestBody RefreshTokenRequest request) {
        refreshService.logout(principal.getName(), request.refreshToken());
    }
}
