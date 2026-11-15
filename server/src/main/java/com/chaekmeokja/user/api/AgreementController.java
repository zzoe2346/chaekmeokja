package com.chaekmeokja.user.api;

import java.security.Principal;

import com.chaekmeokja.user.application.AgreementService;

import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 가입 동의: 약관·개인정보 처리방침 두 버전(AUTH-04, docs/work/2026-11-16-user-agreement-two-checks/spec.md). 로그인이 필요하다.
 */
@RestController
@RequestMapping("/me/agreements")
class AgreementController {

	private final AgreementService agreementService;

	AgreementController(AgreementService agreementService) {
		this.agreementService = agreementService;
	}

	/** 200, 본문은 {@code GET /me}의 agreements와 같은 모양 */
	@PostMapping
	MeResponse.Agreements confirm(Principal principal, @RequestBody AgreementRequest request) {
		return MeResponse.Agreements.from(agreementService.confirm(principal.getName(), request.termsVersion(),
				request.privacyVersion()));
	}

}
