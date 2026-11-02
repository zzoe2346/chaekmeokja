package com.chaekmeokja.auth.api;

import com.chaekmeokja.auth.application.LoginService;
import com.chaekmeokja.auth.application.ProviderCredentials;
import com.chaekmeokja.common.web.PublicApi;

import jakarta.validation.Valid;

import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 인증 API(docs/dev/api/auth.md).
 */
@RestController
@RequestMapping("/auth")
class AuthController {

	private final LoginService loginService;

	AuthController(LoginService loginService) {
		this.loginService = loginService;
	}

	@PublicApi
	@PostMapping("/{provider}/login")
	LoginResponse login(@PathVariable String provider, @Valid @RequestBody LoginRequest request) {
		return LoginResponse.from(loginService.login(provider,
				new ProviderCredentials(request.token(), request.authorizationCode(), request.nonce())));
	}

}
