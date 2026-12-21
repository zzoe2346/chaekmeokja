package com.chaekmeokja.library.api;

import com.chaekmeokja.library.application.DrawerService;
import java.security.Principal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 서랍: 책을 아직 고르지 않은 사진 묶음(스캔의 "나중에 고르기"). 로그인이 필요하다.
 */
@RestController
@RequestMapping("/drawer")
class DrawerController {

    private final DrawerService drawerService;

    DrawerController(DrawerService drawerService) {
        this.drawerService = drawerService;
    }

    @GetMapping
    DrawerResponse get(Principal principal) {
        return DrawerResponse.from(drawerService.drawer(principal.getName()));
    }
}
