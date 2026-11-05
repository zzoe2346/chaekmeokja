-- photo·job: 사진 등록·업로드·분석 작업(CAP-01·04~06, REV-08, LIB-05).
-- 칼럼은 docs/common/data-model.md PAGE_IMAGES·PROCESSING_JOBS·STORAGE_DELETIONS를 따른다
-- (docs/work/2026-11-05-photo-capture/spec.md "데이터").

-- 살아 있는(replaced가 아닌) 사진 수. 아직 안 올라간 registered도 센다. 상수 기본값이라 테이블을 다시 쓰지 않는다
ALTER TABLE reading_sessions ADD COLUMN photo_count int NOT NULL DEFAULT 0;

CREATE TABLE page_images (
    id              bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    -- 밖으로 내보내는 ID(ph_ + 임의 문자열)
    public_id       text        NOT NULL UNIQUE,
    user_id         bigint      NOT NULL REFERENCES users (id),
    session_id      bigint      NOT NULL REFERENCES reading_sessions (id),
    shot_order      int         NOT NULL,
    page_number     int,
    -- registered · queued · processing · ready · low_ocr · failed · replaced
    status          text        NOT NULL,
    storage_key     text        NOT NULL,
    content_type    text        NOT NULL,
    byte_size       bigint      NOT NULL,
    blur_score      double precision,
    -- 앱이 기기에서 읽은 글자(실험). 내용은 검사하지 않고 그대로 둔다
    client_ocr      jsonb,
    -- 워커가 쓴다
    ocr_confidence  double precision,
    -- 다시 찍기로 이 사진을 바꾼 새 사진
    replaced_by     bigint REFERENCES page_images (id),
    -- 같은 사진의 재전송(ADR 0010). request_hash는 요청 본문의 지문
    idempotency_key text        NOT NULL,
    request_hash    text        NOT NULL,
    uploaded_at     timestamptz,
    created_at      timestamptz NOT NULL,
    updated_at      timestamptz NOT NULL
);

-- 같은 사용자의 같은 키는 사진 하나(동시에 와도)
CREATE UNIQUE INDEX ux_page_images_user_key ON page_images (user_id, idempotency_key);
-- 한 세션의 한 자리에는 살아 있는 사진 하나
CREATE UNIQUE INDEX ux_page_images_session_order ON page_images (session_id, shot_order) WHERE status <> 'replaced';
CREATE INDEX ix_page_images_replaced_by ON page_images (replaced_by) WHERE replaced_by IS NOT NULL;

CREATE TABLE processing_jobs (
    id           bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    job_type     text        NOT NULL, -- analyze_photo (embed_highlight는 그 폴더가 더한다)
    image_id     bigint      NOT NULL REFERENCES page_images (id),
    status       text        NOT NULL, -- queued · processing · done · failed
    -- 가져갈 때 센다. 워커의 시도 번호(ADR 0011)
    attempts     int         NOT NULL,
    run_after    timestamptz NOT NULL,
    locked_until timestamptz,
    last_error   text,
    created_at   timestamptz NOT NULL,
    updated_at   timestamptz NOT NULL
);

-- 사진당 분석 작업 하나(완료 통보가 동시에 와도)
CREATE UNIQUE INDEX ux_processing_jobs_analyze ON processing_jobs (image_id) WHERE job_type = 'analyze_photo';
-- 워커가 가져가는 두 갈래(ADR 0011)
CREATE INDEX ix_processing_jobs_queued ON processing_jobs (run_after) WHERE status = 'queued';
CREATE INDEX ix_processing_jobs_lease ON processing_jobs (locked_until) WHERE status = 'processing';

-- 저장소에서 지울 파일. 지우는 쪽 트랜잭션 안에서 넣고, 서버 예약 작업이 지운 뒤 줄을 지운다
CREATE TABLE storage_deletions (
    id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    storage_key text        NOT NULL,
    attempts    int         NOT NULL DEFAULT 0,
    -- 오류 종류만(메시지 전문은 남기지 않는다)
    last_error  text,
    created_at  timestamptz NOT NULL
);
