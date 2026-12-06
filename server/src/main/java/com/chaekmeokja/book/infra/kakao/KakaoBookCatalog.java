package com.chaekmeokja.book.infra.kakao;

import java.net.http.HttpClient;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;

import com.chaekmeokja.book.application.BookCatalog;
import com.chaekmeokja.book.application.FoundBook;
import com.chaekmeokja.common.config.BookSearchProperties;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.RestClient;

/**
 * 카카오 책 검색 API({@code GET /v3/search/book?target=title}). 키는 {@code Authorization: KakaoAK <키>}로 보낸다.
 * 다시 보내지 않는다. 실패(4xx·5xx·연결 실패·시간 초과)는 예외로 올라가고 서비스가 503으로 바꾼다.
 * 검색어·키·응답 본문은 로그에 남기지 않는다.
 * <p>
 * 옮기는 규칙: 빈 문자열은 {@code null}, ISBN은 {@code "ISBN10 ISBN13"} 중 13자리를 먼저, 표지가 {@code http://}면
 * {@code https://}로 바꾼다(카카오 CDN은 https도 준다). 제목이 빈 책은 뺀다.
 */
@Component
class KakaoBookCatalog implements BookCatalog {

	private final BookSearchProperties properties;

	private final RestClient http;

	KakaoBookCatalog(BookSearchProperties properties) {
		this.properties = properties;
		JdkClientHttpRequestFactory requestFactory = new JdkClientHttpRequestFactory(
				HttpClient.newBuilder().connectTimeout(properties.timeout()).build());
		requestFactory.setReadTimeout(properties.timeout());
		this.http = RestClient.builder().requestFactory(requestFactory).baseUrl(properties.baseUrl()).build();
	}

	@Override
	public List<FoundBook> search(String query, int size) {
		if (!properties.enabled()) {
			throw new BookCatalogException("카카오 키가 없다");
		}
		KakaoResponse response = http.get()
			.uri("/v3/search/book?target=title&query={query}&size={size}", query, size)
			.header("Authorization", "KakaoAK " + properties.apiKey())
			.retrieve()
			.body(KakaoResponse.class);
		if (response == null || response.documents() == null) {
			throw new BookCatalogException("카카오 응답에 documents가 없다");
		}
		List<FoundBook> books = new ArrayList<>();
		for (Document d : response.documents()) {
			String title = blankToNull(d.title());
			if (title == null) {
				continue;
			}
			books.add(new FoundBook(title, authors(d.authors()), blankToNull(d.publisher()), isbn(d.isbn()),
					cover(d.thumbnail())));
			if (books.size() == size) {
				break;
			}
		}
		return books;
	}

	private static List<String> authors(List<String> authors) {
		if (authors == null) {
			return List.of();
		}
		return authors.stream().map(KakaoBookCatalog::blankToNull).filter(a -> a != null).toList();
	}

	/** {@code "ISBN10 ISBN13"}(어느 쪽이든 빠질 수 있다)에서 13자리를 먼저, 없으면 10자리 */
	static String isbn(String value) {
		if (value == null) {
			return null;
		}
		String isbn10 = null;
		for (String part : value.strip().split("\\s+")) {
			if (part.length() == 13) {
				return part;
			}
			if (part.length() == 10 && isbn10 == null) {
				isbn10 = part;
			}
		}
		return isbn10;
	}

	/** 평문 http 표지는 https로 올린다. https 주소인지는 서비스가 다시 본다 */
	static String cover(String thumbnail) {
		String url = blankToNull(thumbnail);
		if (url != null && url.toLowerCase(Locale.ROOT).startsWith("http://")) {
			return "https://" + url.substring("http://".length());
		}
		return url;
	}

	private static String blankToNull(String value) {
		if (value == null) {
			return null;
		}
		String stripped = value.strip();
		return stripped.isEmpty() ? null : stripped;
	}

	/** 카카오 응답에서 쓰는 칸만 */
	@JsonIgnoreProperties(ignoreUnknown = true)
	record KakaoResponse(List<Document> documents) {
	}

	@JsonIgnoreProperties(ignoreUnknown = true)
	record Document(String title, List<String> authors, String publisher, String isbn, String thumbnail) {
	}

}
