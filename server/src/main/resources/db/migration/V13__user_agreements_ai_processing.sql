-- user: AI 처리 안내 버전(AUTH-05, docs/work/2026-11-13-user-ai-consent/spec.md). 칼럼은 docs/common/data-model.md USER_AGREEMENTS를 따른다.
-- 이 칸 전에 남긴 행은 비어 있다. 새 행은 서비스가 지금 버전과 같은지 본 값만 들어간다.

ALTER TABLE user_agreements ADD COLUMN ai_processing_version text;
