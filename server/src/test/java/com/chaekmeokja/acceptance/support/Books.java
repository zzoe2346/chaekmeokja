package com.chaekmeokja.acceptance.support;

import java.util.LinkedHashMap;
import java.util.Map;

import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.client.RestTestClient;

/**
 * 책 추가({@code POST /books}, docs/dev/api/library.md). 독서 세션·사진처럼 책이 있어야 하는 다른 기능의 인수 테스트도
 * "책이 하나 있는 사용자"를 이것으로 만든다. 책 추가 자체의 규칙은 library 인수 테스트(Lib03AddBookTest)가 본다.
 */
public final class Books {

	private Books() {
	}

	/** {@code POST /books}. {@code author}가 null이면 본문에 저자 칸을 넣지 않는다 */
	public static RestTestClient.ResponseSpec post(TestUser user, String title, String author) {
		Map<String, Object> body = new LinkedHashMap<>();
		body.put("title", title);
		if (author != null) {
			body.put("author", author);
		}
		return user.api().post().uri("/books").contentType(MediaType.APPLICATION_JSON).body(body).exchange();
	}

	/** 책을 추가하고(201) 책 ID(bk_…)를 돌려준다 */
	public static String add(TestUser user, String title, String author) {
		return ApiAssertions.expectJson(post(user, title, author), 201).get("id").asString();
	}

}
