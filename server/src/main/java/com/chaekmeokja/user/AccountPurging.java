package com.chaekmeokja.user;

/**
 * 지운 계정의 데이터를 완전히 지운다(SET-05, P-DATA-01). 그 계정의 데이터를 가진 모듈(book, highlight, reminder, event, auth)이
 * 받아 자기 행을 지운다.
 * <p>
 * Spring 동기 이벤트로, user의 예약 작업이 {@code users} 행을 잠근 뒤({@code FOR UPDATE SKIP LOCKED}) 같은 트랜잭션에서 낸다.
 * 리스너는 {@code @EventListener}로 받고, 하나라도 실패하면 그 계정의 삭제가 모두 되돌려져 다음 실행에서 다시 한다. 리스너가 끝나면
 * user가 동의 기록, 기기, 사용자 행을 지운다. 사용자 행을 가리키는 행이 남으면 외래 키에 걸려 실패하므로, 새 표를 만드는 모듈은 이
 * 이벤트를 받아 지워야 한다. 저장소의 파일은 트랜잭션 안에서 지우지 말고 지울 목록({@code storage_deletions})에 남긴다.
 *
 * @param userId 지울 계정의 내부 ID(다른 모듈 표의 {@code user_id})
 */
public record AccountPurging(long userId) {
}
