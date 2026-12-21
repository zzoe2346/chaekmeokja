package com.chaekmeokja.user.api;

import com.chaekmeokja.user.application.AccountDeletionService;
import com.chaekmeokja.user.application.MeService;
import java.security.Principal;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;

/**
 * 내 정보. 로그인이 필요하다. {@link Principal}의 이름은 액세스 토큰의 sub(us_…)다.
 */
@RestController
@RequestMapping("/me")
class MeController {

    private final MeService meService;

    private final AccountDeletionService accountDeletionService;

    MeController(MeService meService, AccountDeletionService accountDeletionService) {
        this.meService = meService;
        this.accountDeletionService = accountDeletionService;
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

    /** 계정 삭제(SET-05). 202, 본문 없음. 본문이 없으면 confirm이 없는 것과 같다(422) */
    @DeleteMapping
    @ResponseStatus(HttpStatus.ACCEPTED)
    void delete(Principal principal, @RequestBody(required = false) DeleteAccountRequest request) {
        DeleteAccountRequest body = request == null ? new DeleteAccountRequest(null, null) : request;
        AccountDeletionService.Reason reason = body.reason() == null
                ? null
                : new AccountDeletionService.Reason(
                        body.reason().code(), body.reason().text());
        accountDeletionService.delete(principal.getName(), body.confirm(), reason);
    }
}
