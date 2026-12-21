package com.chaekmeokja.user;

import java.time.LocalTime;
import java.time.ZoneId;

/**
 * 복습(reminder)이 사용자마다 오늘 문장을 고르고 푸시를 보낼 때 보는 설정.
 *
 * @param userId 내부 ID
 * @param zoneId 사용자 시간대. 비어 있으면 설정의 처음 값({@code default-time-zone})
 * @param reviewEnabled 복습 알림을 켰는지
 * @param notifyAt 알림 현지 시각. 비어 있으면 설정의 처음 값({@code default-review-time}, P-RVW-01)
 * @param hidePreview 푸시에 문장을 숨기는지(RVW-02)
 */
public record ReminderProfile(
        long userId, ZoneId zoneId, boolean reviewEnabled, LocalTime notifyAt, boolean hidePreview) {}
