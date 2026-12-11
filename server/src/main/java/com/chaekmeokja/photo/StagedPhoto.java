package com.chaekmeokja.photo;

/**
 * 저장소에 먼저 올린, 아직 사진 행이 없는 파일({@link Photos#stage}). 사진 행을 넣는 트랜잭션이 실패하면 {@link Photos#discard}로 치운다.
 *
 * @param publicId 넣을 사진의 공개 ID(ph_…). 저장소 키도 이것으로 정해진다
 * @param contentType 파일 타입
 * @param byteSize 올린 크기
 */
public record StagedPhoto(String publicId, String contentType, long byteSize) {
}
