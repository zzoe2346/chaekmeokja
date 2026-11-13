package com.chaekmeokja.user.api;

import java.security.Principal;

import com.chaekmeokja.user.application.AgreementService;

import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 나이 확인·약관 고지·AI 처리 동의(AUTH-04, AUTH-05, docs/work/2026-11-13-user-ai-consent/spec.md). 로그인이 필요하다.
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
		return MeResponse.Agreements.from(agreementService.confirm(principal.getName(), request.ageConfirmed(),
				request.termsVersion(), request.privacyVersion(), request.aiProcessingVersion()));
	}

}
