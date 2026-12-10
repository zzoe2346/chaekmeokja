-- sample: 온보딩 예시 책(윤동주 「하늘과 바람과 별과 시」). 사용자마다 처음 만든 책·세션·사진을 하나 기억해, 다시 불러도 같은 것을 준다.
-- book_id·session_id·image_id에는 외래 키를 두지 않는다. 사용자가 예시 책을 지우면(책 삭제가 세션·사진을 함께 지운다) 이 행이 남고,
-- 서버가 다음 요청에서 책이 없는 것을 보고 이 행을 지운 뒤 새로 만든다. user_id는 계정 완전 삭제 때 sample 모듈이 먼저 지운다.

CREATE TABLE sample_books (
    user_id    bigint      PRIMARY KEY REFERENCES users (id),
    book_id    bigint      NOT NULL,
    session_id bigint      NOT NULL,
    image_id   bigint      NOT NULL,
    created_at timestamptz NOT NULL
);
