package com.chaekmeokja.sample.api;

import com.chaekmeokja.sample.application.SampleBookService;
import java.security.Principal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 온보딩 API.
 */
@RestController
@RequestMapping("/onboarding")
class OnboardingController {

    private final SampleBookService service;

    OnboardingController(SampleBookService service) {
        this.service = service;
    }

    /** 로그인이 필요하다. 본문 없음. 예시 책·세션·사진을 만들거나, 이미 만들었으면 그것을 준다 */
    @PostMapping("/sample-book")
    SampleBookResponse sampleBook(Principal principal) {
        return SampleBookResponse.from(service.create(principal.getName()));
    }
}
