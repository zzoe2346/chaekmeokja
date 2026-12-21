package com.chaekmeokja.book.infra.kakao;

import com.chaekmeokja.book.application.BookCatalog;
import com.chaekmeokja.book.application.FoundBook;
import com.chaekmeokja.common.config.BookSearchProperties;
import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.net.URI;
import java.net.URLDecoder;
import java.net.http.HttpClient;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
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
 * <p>
 * 표지 썸네일({@code search1.kakaocdn.net/thumb/R120x174...?fname=<원본>})은 120×174로 작다. {@code fname}에 든 원본
 * 주소가 다음 CDN({@code *.daumcdn.net})이면 그 원본(대개 400×680 안팎)을 https로 쓴다. 카카오가 약속한 형식이 아니라서,
 * {@code fname}이 없거나 다른 곳을 가리키면 썸네일 주소를 그대로 쓴다.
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
        this.http = RestClient.builder()
                .requestFactory(requestFactory)
                .baseUrl(properties.baseUrl())
                .build();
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
            books.add(new FoundBook(
                    title, authors(d.authors()), blankToNull(d.publisher()), isbn(d.isbn()), cover(d.thumbnail())));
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
        return authors.stream()
                .map(KakaoBookCatalog::blankToNull)
                .filter(a -> a != null)
                .toList();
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

    /** 썸네일 안의 원본 주소를 먼저 쓰고, 평문 http 표지는 https로 올린다. https 주소인지는 서비스가 다시 본다 */
    static String cover(String thumbnail) {
        String url = blankToNull(thumbnail);
        String original = original(url);
        return https(original != null ? original : url);
    }

    private static String https(String url) {
        if (url != null && url.toLowerCase(Locale.ROOT).startsWith("http://")) {
            return "https://" + url.substring("http://".length());
        }
        return url;
    }

    /** {@code *.kakaocdn.net/thumb/...?fname=<원본>}의 원본 주소. 원본이 {@code *.daumcdn.net}이 아니면 {@code null} */
    private static String original(String url) {
        if (url == null) {
            return null;
        }
        try {
            URI thumb = URI.create(url);
            String host = thumb.getHost();
            String query = thumb.getRawQuery();
            if (host == null || query == null || !host.toLowerCase(Locale.ROOT).endsWith(".kakaocdn.net")) {
                return null;
            }
            for (String pair : query.split("&")) {
                if (!pair.startsWith("fname=")) {
                    continue;
                }
                String value = URLDecoder.decode(pair.substring("fname=".length()), StandardCharsets.UTF_8);
                URI source = URI.create(value);
                String scheme = source.getScheme();
                String sourceHost = source.getHost();
                if (scheme != null
                        && sourceHost != null
                        && (scheme.equalsIgnoreCase("http") || scheme.equalsIgnoreCase("https"))
                        && sourceHost.toLowerCase(Locale.ROOT).endsWith(".daumcdn.net")) {
                    return value;
                }
                return null;
            }
            return null;
        } catch (IllegalArgumentException e) {
            return null;
        }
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
    record KakaoResponse(List<Document> documents) {}

    @JsonIgnoreProperties(ignoreUnknown = true)
    record Document(String title, List<String> authors, String publisher, String isbn, String thumbnail) {}
}
