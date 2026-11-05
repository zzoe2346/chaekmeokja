package com.chaekmeokja.session;

import java.time.Instant;

/**
 * 열린 세션(서재 홈의 {@code openSession}, SES-01). 앱은 이 세션이 있으면 서재 대신 독서 중 화면으로 간다.
 *
 * @param id 세션의 공개 ID(se_…)
 * @param bookId 책의 공개 ID(bk_…)
 * @param photoCount 살아 있는 사진 수(다시 찍기로 바뀐 사진은 세지 않는다)
 */
public record OpenSession(String id, String bookId, Instant startedAt, int photoCount) {
}
