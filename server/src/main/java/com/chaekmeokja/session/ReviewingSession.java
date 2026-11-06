package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 되짚어 보기를 기다리는({@code reviewing}) 세션 한 개(서재 홈의 {@code pending}, REV-13).
 *
 * @param id 세션의 내부 ID
 * @param publicId 세션의 공개 ID(se_…)
 * @param bookId 책의 내부 ID
 * @param photoCount 살아 있는 사진 수
 */
public record ReviewingSession(long id, String publicId, long bookId, int photoCount, Instant endedAt) {
}
