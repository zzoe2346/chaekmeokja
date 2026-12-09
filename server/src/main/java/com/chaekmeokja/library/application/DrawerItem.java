package com.chaekmeokja.library.application;

import java.time.Instant;
import java.util.List;

/**
 * 서랍의 사진 묶음 한 개(책을 아직 고르지 않은 세션).
 *
 * @param sessionId 세션의 공개 ID(se_…)
 * @param capturedAt 찍기 시작한 시각(세션의 {@code started_at})
 * @param photoCount 살아 있는 사진 수
 * @param photoIds 살아 있는 사진의 공개 ID(ph_…)를 찍은 순서로 앞에서 최대 {@link DrawerService#PREVIEW_PHOTOS}개
 */
public record DrawerItem(String sessionId, Instant capturedAt, int photoCount, List<String> photoIds) {
}
