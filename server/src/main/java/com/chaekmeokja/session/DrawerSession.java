package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 서랍의 세션 한 개: 책을 아직 고르지 않고 {@code done}이 아닌 세션(GET /drawer).
 *
 * @param id 세션의 내부 ID(사진 행의 {@code session_id})
 * @param publicId 세션의 공개 ID(se_…)
 * @param startedAt 세션을 만든(사진을 찍기 시작한) 시각
 * @param photoCount 살아 있는 사진 수
 */
public record DrawerSession(long id, String publicId, Instant startedAt, int photoCount) {
}
