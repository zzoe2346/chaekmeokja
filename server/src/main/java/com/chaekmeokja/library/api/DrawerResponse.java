package com.chaekmeokja.library.api;

import com.chaekmeokja.library.application.Drawer;
import java.time.Instant;
import java.util.List;

/**
 * 서랍({@code GET /drawer}). 상한({@code drawer-limit})까지 한 번에 주고 페이지를 나누지 않는다. {@code pageCount}는 상한 밖
 * 묶음까지 센 서랍 전체의 사진 수다.
 */
record DrawerResponse(List<Item> items, int pageCount) {

    static DrawerResponse from(Drawer drawer) {
        return new DrawerResponse(
                drawer.items().stream()
                        .map(i -> new Item(i.sessionId(), i.capturedAt(), i.photoCount(), i.photoIds()))
                        .toList(),
                drawer.pageCount());
    }

    /**
     * @param sessionId 세션의 공개 ID(se_…). 책을 고를 때 {@code PATCH /sessions/{sessionId}/book}
     * @param capturedAt 찍기 시작한 시각
     * @param photoCount 살아 있는 사진 수
     * @param photoIds 앞에서 최대 3장의 사진 공개 ID(ph_…), 찍은 순서
     */
    record Item(String sessionId, Instant capturedAt, int photoCount, List<String> photoIds) {}
}
