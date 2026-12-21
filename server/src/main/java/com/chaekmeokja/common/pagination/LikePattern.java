package com.chaekmeokja.common.pagination;

/**
 * 검색어를 SQL {@code LIKE}·{@code ILIKE}의 부분 일치 무늬로 바꾼다. {@code %}·{@code _}·{@code \}는 글자 그대로 찾도록 {@code \}로
 * 이스케이프한다. 쿼리는 {@code ESCAPE '\'}를 붙여 쓴다.
 */
public final class LikePattern {

    private LikePattern() {}

    /** {@code %<이스케이프한 q>%} */
    public static String contains(String q) {
        StringBuilder out = new StringBuilder(q.length() + 2).append('%');
        for (char c : q.toCharArray()) {
            if (c == '%' || c == '_' || c == '\\') {
                out.append('\\');
            }
            out.append(c);
        }
        return out.append('%').toString();
    }
}
