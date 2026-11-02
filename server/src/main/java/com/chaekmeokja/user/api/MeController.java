package com.chaekmeokja.user.api;

import java.security.Principal;

import com.chaekmeokja.user.application.AgreementService;
import com.chaekmeokja.user.application.MeService;

import jakarta.validation.Valid;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 내 정보(docs/dev/api/settings.md). 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
@RequestMapping("/me")
class MeController {

	private final MeService meService;

	private final AgreementService agreementService;

	MeController(MeService meService, AgreementService agreementService) {
		this.meService = meService;
		this.agreementService = agreementService;
	}

	@GetMapping
	MeResponse me(Principal principal) {
		return MeResponse.from(meService.find(principal.getName()));
	}

	/** 첫 가입 직후 나이 확인·약관 고지(AUTH-04). 응답은 {@code GET /me}의 {@code agreements}와 같은 모양 */
	@PostMapping("/agreements")
	MeResponse.Agreements confirmAgreements(Principal principal, @Valid @RequestBody AgreementRequest request) {
		return MeResponse.Agreements.from(
				agreementService.confirm(principal.getName(), request.termsVersion(), request.privacyVersion()));
	}

}
