package com.chaekmeokja.user.api;

import java.security.Principal;

import com.chaekmeokja.user.application.MeService;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;

/**
 * 내 정보(docs/work/2026-10-30-settings/spec.md). 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
@RequestMapping("/me")
class MeController {

	private final MeService meService;

	MeController(MeService meService) {
		this.meService = meService;
	}

	@GetMapping
	MeResponse me(Principal principal) {
		return MeResponse.from(meService.find(principal.getName()));
	}

	/** 보낸 칸만 바꾸고 {@code GET /me}와 같은 본문을 돌려준다(SET-01, SET-02, ACT-06) */
	@PatchMapping("/settings")
	MeResponse changeSettings(Principal principal, @RequestBody JsonNode body) {
		return MeResponse.from(meService.changeSettings(principal.getName(), SettingsRequest.read(body)));
	}

}
