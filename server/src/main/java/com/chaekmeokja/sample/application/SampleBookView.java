package com.chaekmeokja.sample.application;

/** 예시 책의 공개 ID들. api가 응답으로 옮긴다 */
public record SampleBookView(String bookId, String sessionId, String photoId) {
}
