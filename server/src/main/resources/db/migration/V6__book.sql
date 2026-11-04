-- book: 서재의 책(LIB-01·03~06). 칼럼은 docs/common/data-model.md BOOKS를 따른다.

CREATE TABLE books (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(bk_ + 임의 문자열)
    public_id    text        NOT NULL UNIQUE,
    user_id      bigint      NOT NULL REFERENCES users (id),
    -- 앞뒤 공백을 지운 값. 저자가 없으면 null
    title        text        NOT NULL,
    author       text,
    -- 같은 책 비교용(NFC → 앞뒤 공백 제거 → 소문자). 저자가 없으면 ''
    title_key    text        NOT NULL,
    author_key   text        NOT NULL,
    status       text        NOT NULL, -- reading · finished
    -- 마지막으로 독서를 시작한 시각. session-capture가 채운다
    last_read_at timestamptz,
    created_at   timestamptz NOT NULL,
    updated_at   timestamptz NOT NULL
);

-- 같은 사용자의 같은 책은 하나(동시에 추가해도). 중복 검사도 이 인덱스로 찾는다
CREATE UNIQUE INDEX ux_books_user_key ON books (user_id, title_key, author_key);
-- 목록 순서: 마지막으로 읽은 시각(없으면 추가한 시각) 내림차순, 같으면 public_id 내림차순.
-- public_id는 바이트 순서(COLLATE "C")로 비교한다. DB 기본 로캘 순서는 대소문자를 섞어 커서 비교와 정렬이 어긋날 수 있다
CREATE INDEX ix_books_user_list ON books (user_id, status, (coalesce(last_read_at, created_at)) DESC, public_id COLLATE "C" DESC);
