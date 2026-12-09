package com.chaekmeokja.library.application;

import java.util.List;

/**
 * 서랍({@code GET /drawer})에 모은 값.
 *
 * @param items 사진 묶음, 시작 최근 순으로 최대 {@code drawer-limit}개
 * @param pageCount 서랍 전체(상한 밖 묶음까지)의 살아 있는 사진 수
 */
public record Drawer(List<DrawerItem> items, int pageCount) {
}
