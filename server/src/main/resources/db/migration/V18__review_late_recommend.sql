-- 되짚어 보기 AI 추천을 버튼으로 받는다. 워커는 분석에서 추천 순위를 고르지 않고(LLM 호출 없음) 문장·표시만 저장한다.
-- 사용자가 "AI 추천 받기"를 누르면 서버가 rank_photo 작업을 넣고, 워커가 page_sentences.llm_rank를 채운다.

-- 추천 상태. none: 아직 받지 않음(버튼), pending: 고르는 중(서버가 쓴다), done: 끝(워커가 쓴다, 추천이 없어도 done).
-- 상수 기본값이라 테이블을 다시 쓰지 않는다
ALTER TABLE page_images ADD COLUMN rank_status text NOT NULL DEFAULT 'none'
    CONSTRAINT ck_page_images_rank_status CHECK (rank_status IN ('none', 'pending', 'done'));

-- 분석 때 이미 순위를 받은 사진은 끝난 것으로 둔다(지금까지 보이던 추천이 그대로 보이게)
UPDATE page_images p SET rank_status = 'done'
WHERE EXISTS (SELECT 1 FROM page_sentences s WHERE s.image_id = p.id AND s.llm_rank IS NOT NULL);

-- rank_photo는 analyze_photo처럼 image_id만 가진다. 제약을 넓히려면 다시 만들어야 한다(조건만 넓어지고 있던 행은 그대로 맞다)
ALTER TABLE processing_jobs DROP CONSTRAINT ck_processing_jobs_target;
ALTER TABLE processing_jobs ADD CONSTRAINT ck_processing_jobs_target CHECK (
    (job_type IN ('analyze_photo', 'rank_photo') AND image_id IS NOT NULL AND highlight_id IS NULL)
    OR (job_type = 'embed_highlight' AND highlight_id IS NOT NULL AND image_id IS NULL));

-- 사진당 추천 작업 하나(두 번 눌러도)
CREATE UNIQUE INDEX ux_processing_jobs_rank ON processing_jobs (image_id) WHERE job_type = 'rank_photo';
