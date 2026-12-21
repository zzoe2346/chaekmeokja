package com.chaekmeokja.common.api;

import com.chaekmeokja.common.config.AppVersionProperties;
import com.chaekmeokja.common.config.BookSearchProperties;
import com.chaekmeokja.common.config.PolicyProperties;
import com.chaekmeokja.common.web.PublicApi;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 앱을 열 때 처음 부르는 설정(인증 없음). 정책 값을 앱 심사 없이 서버에서 바꾸기 위해 있다.
 */
@RestController
@RequestMapping("/app-config")
class AppConfigController {

    private final AppConfigResponse response;

    AppConfigController(AppVersionProperties app, PolicyProperties policies, BookSearchProperties bookSearch) {
        // 설정은 시작할 때 정해지고 바뀌지 않으므로 응답을 한 번만 만든다
        this.response = AppConfigResponse.from(app, policies, bookSearch);
    }

    @PublicApi
    @GetMapping
    AppConfigResponse get() {
        return response;
    }
}
