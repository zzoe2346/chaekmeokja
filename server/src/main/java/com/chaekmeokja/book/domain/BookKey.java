package com.chaekmeokja.book.domain;

import java.text.Normalizer;
import java.util.Locale;

/**
 * 같은 책인지 가리는 비교용 키(LIB-03): NFC 정규화 → 앞뒤 공백 제거 → 소문자. 저자가 없으면 {@code ""}.
 * 가운데 공백은 그대로 둔다.
 */
public final class BookKey {

    private BookKey() {}

    public static String of(String value) {
        if (value == null) {
            return "";
        }
        return Normalizer.normalize(value, Normalizer.Form.NFC).strip().toLowerCase(Locale.ROOT);
    }
}
