package com.chaekmeokja.photo.application;

import tools.jackson.databind.JsonNode;

/**
 * 사진 등록 요청 본문({@code POST /sessions/{id}/photos}). 칸은 모두 검사 전 값이다.
 *
 * @param pageNumber 없으면 {@code null}
 * @param replacesPhotoId 다시 찍기면 이전 사진의 공개 ID(ph_…)
 * @param clientOcr 앱이 기기에서 읽은 글자(version 1, CAP-08). 모양은 {@code ClientOcrRules}가 본다
 */
public record RegisterPhoto(
        Integer shotOrder,
        Integer pageNumber,
        String contentType,
        Long byteSize,
        Double blurScore,
        String replacesPhotoId,
        JsonNode clientOcr) {}
