package com.chaekmeokja.library.api;

import com.chaekmeokja.library.application.LibraryService;
import java.security.Principal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/**
 * 서재 홈(S03). 앱이 열 때 한 번 부른다. 로그인이 필요하다.
 */
@RestController
@RequestMapping("/library")
class LibraryController {

    private final LibraryService libraryService;

    LibraryController(LibraryService libraryService) {
        this.libraryService = libraryService;
    }

    /** LIB-01 */
    @GetMapping
    LibraryResponse get(Principal principal) {
        return LibraryResponse.from(libraryService.find(principal.getName()));
    }
}
