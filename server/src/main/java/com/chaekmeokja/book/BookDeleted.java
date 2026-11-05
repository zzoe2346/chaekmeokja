package com.chaekmeokja.book;

/**
 * 책을 지웠다(LIB-05, P-DATA-02). 그 책의 데이터를 가진 모듈(session, photo, highlight, action, reminder)이 받아
 * 자기 행을 지운다.
 * <p>
 * Spring 동기 이벤트로, {@code books} 행을 잠근 뒤({@code FOR UPDATE}) 지우기 전에 같은 트랜잭션에서 나간다. 리스너는
 * 그 잠금에 기대어 확인과 삭제 사이에 같은 책의 독서 시작이 끼어들지 않는다고 본다(session). 리스너는 {@code @EventListener}로 받고
 * ({@code @TransactionalEventListener}·{@code @ApplicationModuleListener}가 아니다), 실패하면 책도 지워지지 않는다.
 * 저장소의 사진 파일은 트랜잭션 안에서 지우지 말고 지울 목록으로 남긴다(spec "DELETE /books/{bookId}").
 *
 * @param bookId 지운 책의 내부 ID(다른 모듈 표의 {@code book_id})
 */
public record BookDeleted(long bookId) {
}
