-- book: 책 찾기(카카오)에서 고른 책의 표지·ISBN·출판사. 직접 입력한 책은 모두 null이다.
-- 서버는 표지 그림을 내려받지 않는다. 주소만 두고 앱이 받아 캐시한다.

ALTER TABLE books ADD COLUMN cover_url text;  -- 절대 https 주소
ALTER TABLE books ADD COLUMN isbn text;       -- ISBN13이 있으면 그것, 없으면 ISBN10
ALTER TABLE books ADD COLUMN publisher text;
