-- 지운 계정 완전 삭제(docs/work/2026-11-15-user-account-purge-daily/spec.md "데이터").
-- 예약 작업의 고르기(deleted_at <= ? ORDER BY deleted_at, id)와 세기가 쓴다. 지운 계정만 담고, 지운 계정은 1~2일 뒤 행째 사라져 늘 작다.
CREATE INDEX ix_users_deleted ON users (deleted_at, id) WHERE deleted_at IS NOT NULL;
