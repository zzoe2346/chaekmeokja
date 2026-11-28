package com.chaekmeokja.session;

import java.util.List;

/**
 * 세션을 지우기 직전이다(책 지우기 LIB-05, 세션 취소 SEO-180). 그 세션의 데이터를 가진 모듈(photo·action)이 받아 자기 행을 지운다.
 * <p>
 * Spring 동기 이벤트로, 세션 행을 지우기 전에 같은 트랜잭션에서 나간다. 리스너는 {@code @EventListener}로 받고, 실패하면 책도
 * 세션도 지워지지 않는다. 저장소 파일은 트랜잭션 안에서 지우지 말고 지울 목록({@code storage_deletions})으로 남긴다.
 *
 * @param sessionIds 지울 세션의 내부 ID(다른 모듈 표의 {@code session_id})
 */
public record SessionsDeleting(List<Long> sessionIds) {
}
