-- 스캔 세션: 탭 바의 스캔 버튼으로 사진만 찍은 세션. 독서 시간을 재지 않으므로 기록 탭의 읽은 시간·횟수·날과 책 상세의 세션 목록에서 빠진다.
-- 문장은 다른 세션과 같이 센다. 책을 고른 뒤에도 스캔 세션이다.
-- 책 없는 세션(V20)은 이 마이그레이션과 같이 처음 배포되므로 기존 행을 채울 것이 없다. 서버가 새 행에 scan을 넣는다.
ALTER TABLE reading_sessions ADD COLUMN scan boolean NOT NULL DEFAULT false;
