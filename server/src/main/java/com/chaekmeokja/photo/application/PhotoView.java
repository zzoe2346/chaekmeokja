package com.chaekmeokja.photo.application;

/**
 * 사진 한 장의 모양(spec "사진 한 장의 모양").
 *
 * @param sessionId 세션의 공개 ID(se_…)
 * @param pageNumber 없으면 {@code null}
 */
public record PhotoView(String photoId, String sessionId, int shotOrder, Integer pageNumber, String status) {
}
