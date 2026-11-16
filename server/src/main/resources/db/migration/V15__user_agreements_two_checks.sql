-- user: 가입 동의를 약관·처리방침 두 체크로 줄인다(AUTH-04, docs/work/2026-11-16-user-agreement-two-checks/spec.md).
-- 나이 확인을 요청에서 지웠고 값은 처음부터 동의한 서버 시각이었으므로 이름만 바꾼다. AI 처리 안내 버전(AUTH-05, 결번)은 지운다.
-- 되살릴 때는 새 버전 파일로 칼럼을 다시 더한다(spec "되살리는 길").

ALTER TABLE user_agreements RENAME COLUMN age_confirmed_at TO agreed_at;
ALTER TABLE user_agreements DROP COLUMN ai_processing_version;
