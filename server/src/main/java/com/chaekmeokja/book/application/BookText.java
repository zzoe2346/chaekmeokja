package com.chaekmeokja.book.application;

import java.net.URI;
import java.net.URISyntaxException;
import java.text.Normalizer;
import java.util.Locale;
import java.util.Map;

/**
 * 제목·저자 칸 검사(LIB-03, LIB-06). 앞뒤 공백을 지운 값으로 검사하고, 그 값을 저장한다.
 * 길이는 NFC로 맞춘 뒤 글자(코드 포인트) 수로 센다. 한글 한 글자가 1자다.
 */
final class BookText {

    private BookText() {}

    /** 지운 뒤 비었거나 길면 {@code invalid}에 안내를 넣고 {@code null} */
    static String title(String value, int maxLength, Map<String, String> invalid) {
        String title = value == null ? "" : value.strip();
        if (title.isEmpty()) {
            invalid.put("title", "제목을 입력해 주세요");
            return null;
        }
        if (length(title) > maxLength) {
            invalid.put("title", "제목은 " + maxLength + "자까지 쓸 수 있어요");
            return null;
        }
        return title;
    }

    /** 없거나 지운 뒤 비었으면 {@code null}(저자 없음). 길면 {@code invalid}에 안내를 넣는다 */
    static String author(String value, int maxLength, Map<String, String> invalid) {
        String author = value == null ? "" : value.strip();
        if (author.isEmpty()) {
            return null;
        }
        if (length(author) > maxLength) {
            invalid.put("author", "저자는 " + maxLength + "자까지 쓸 수 있어요");
            return null;
        }
        return author;
    }

    /**
     * 책 찾기에서 고른 책의 선택 칸(ISBN·출판사). 없거나 지운 뒤 비었으면 {@code null}. 길면 {@code invalid}에 {@code field}로 안내를
     * 넣는다
     */
    static String optional(String field, String label, String value, int maxLength, Map<String, String> invalid) {
        String text = value == null ? "" : value.strip();
        if (text.isEmpty()) {
            return null;
        }
        if (length(text) > maxLength) {
            invalid.put(field, label + "은 " + maxLength + "자까지 쓸 수 있어요");
            return null;
        }
        return text;
    }

    /**
     * 표지 주소. 없거나 비었으면 {@code null}. 호스트가 있는 절대 {@code https} 주소가 아니거나 길면 {@code invalid}에 안내를 넣는다.
     * 앱이 이 주소에서 그림을 받으므로 평문 http와 다른 scheme은 받지 않는다
     */
    static String coverUrl(String value, int maxLength, Map<String, String> invalid) {
        String url = value == null ? "" : value.strip();
        if (url.isEmpty()) {
            return null;
        }
        if (url.length() > maxLength) {
            invalid.put("coverUrl", "표지 주소는 " + maxLength + "자까지 쓸 수 있어요");
            return null;
        }
        if (!isHttpsUrl(url)) {
            invalid.put("coverUrl", "표지 주소는 https 주소로 보내 주세요");
            return null;
        }
        return url;
    }

    /** 호스트가 있는 절대 https 주소인가 */
    static boolean isHttpsUrl(String url) {
        try {
            URI uri = new URI(url);
            return uri.isAbsolute()
                    && "https".equals(uri.getScheme().toLowerCase(Locale.ROOT))
                    && uri.getHost() != null
                    && !uri.getHost().isEmpty();
        } catch (URISyntaxException e) {
            return false;
        }
    }

    private static int length(String value) {
        String nfc = Normalizer.normalize(value, Normalizer.Form.NFC);
        return nfc.codePointCount(0, nfc.length());
    }
}
