package com.chaekmeokja.action.application;

/**
 * PATCH /actions/{actionId}의 칸. 보낸 칸만 바꾼다.
 *
 * @param content 새 문구, 없으면 null
 * @param status {@code todo}·{@code done}, 없으면 null
 */
public record ActionChange(String content, String status) {
}
