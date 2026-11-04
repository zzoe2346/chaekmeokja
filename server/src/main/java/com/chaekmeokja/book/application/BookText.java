package com.chaekmeokja.book.application;

import java.text.Normalizer;
import java.util.Map;

/**
 * 제목·저자 칸 검사(LIB-03, LIB-06). 앞뒤 공백을 지운 값으로 검사하고, 그 값을 저장한다.
 * 길이는 NFC로 맞춘 뒤 글자(코드 포인트) 수로 센다. 한글 한 글자가 1자다.
 */
final class BookText {

	private BookText() {
	}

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

	private static int length(String value) {
		String nfc = Normalizer.normalize(value, Normalizer.Form.NFC);
		return nfc.codePointCount(0, nfc.length());
	}

}
