-- 서랍: 책을 아직 고르지 않은 독서 세션(스캔에서 "나중에 고르기"). book_id가 비어 있고, 사용자가 책을 고르면 채운다.
ALTER TABLE reading_sessions ALTER COLUMN book_id DROP NOT NULL;

-- 사용자당 열린 세션 하나(P-SES-01)는 책이 있는 세션에만 둔다. 책 없는 세션은 이 규칙에서 빠진다
CREATE UNIQUE INDEX ux_reading_sessions_user_open_book ON reading_sessions (user_id)
    WHERE status = 'open' AND book_id IS NOT NULL;
DROP INDEX ux_reading_sessions_user_open;

-- 서랍 목록(GET /drawer): 책 없고 끝나지 않은 세션, 최근 순
CREATE INDEX ix_reading_sessions_user_drawer ON reading_sessions (user_id, started_at DESC)
    WHERE book_id IS NULL AND status <> 'done';
