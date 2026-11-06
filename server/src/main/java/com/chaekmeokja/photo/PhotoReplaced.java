package com.chaekmeokja.photo;

/**
 * 다시 찍기로 이 사진이 바뀌었다(REV-08). 그 사진에서 나온 행을 가진 모듈(review)이 받아 지운다.
 * <p>
 * Spring 동기 이벤트로, 다시 찍기 등록 트랜잭션 안에서 나간다. 리스너는 {@code @EventListener}로 받고, 실패하면 다시 찍기도
 * 되돌아간다.
 *
 * @param imageId 바뀐(이전) 사진의 내부 ID
 */
public record PhotoReplaced(long imageId) {
}
