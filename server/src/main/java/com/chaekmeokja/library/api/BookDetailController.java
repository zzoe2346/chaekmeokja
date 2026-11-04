package com.chaekmeokja.library.api;

import java.security.Principal;

import com.chaekmeokja.library.application.LibraryService;

import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;
import tools.jackson.databind.JsonNode;

/**
 * 책 상세. 책과 그 책의 세션을 모으므로 library가 맡는다(docs/work/2026-11-05-session-reading/spec.md
 * "GET /books/{bookId}의 sessions"). 나머지 {@code /books} API는 book의 {@code BookController}에 있다.
 */
@RestController
@RequestMapping("/books")
class BookDetailController {

	private final LibraryService libraryService;

	BookDetailController(LibraryService libraryService) {
		this.libraryService = libraryService;
	}

	/** LIB-04 */
	@GetMapping("/{bookId}")
	BookDetailResponse get(Principal principal, @PathVariable String bookId) {
		return BookDetailResponse.from(libraryService.bookDetail(principal.getName(), bookId));
	}

	/** LIB-05, LIB-06. 보낸 칸만 바꾸고 {@code GET /books/{bookId}}와 같은 본문을 돌려준다 */
	@PatchMapping("/{bookId}")
	BookDetailResponse change(Principal principal, @PathVariable String bookId, @RequestBody JsonNode body) {
		return BookDetailResponse
			.from(libraryService.changeBook(principal.getName(), bookId, ChangeBookRequest.read(body)));
	}

}
