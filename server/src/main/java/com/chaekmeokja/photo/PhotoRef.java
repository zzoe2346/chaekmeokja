package com.chaekmeokja.photo;

/**
 * 다른 모듈이 보는 사진 한 장.
 *
 * @param id 사진의 내부 ID(다른 모듈 표의 {@code image_id})
 * @param publicId 사진의 공개 ID(ph_…)
 * @param sessionId 세션의 내부 ID
 * @param pageNumber 없으면 {@code null}
 * @param status 사진 상태 값(conventions.md "상태 값")
 */
public record PhotoRef(long id, String publicId, long sessionId, int shotOrder, Integer pageNumber, String status) {
}
