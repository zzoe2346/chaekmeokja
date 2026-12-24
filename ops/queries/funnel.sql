-- 단계별 이탈(퍼널). 사용자가 앱의 어느 단계까지 갔다가 멈췄는지 센다.
-- 읽기만 한다. 결과는 사람 수뿐이라 문장·이메일·ID가 나오지 않는다. 돌리는 법은 ops/README.md "단계별 이탈 보기".
--
-- 단계(뒤 단계에 닿았으면 앞 단계도 지난 것으로 본다. Apple로 바로 가입하면 예시 체험을 건너뛸 수 있다)
--   1 시작함            users
--   2 예시 체험 끝냄     예시 책 세션의 되짚어 보기 완료
--   3 Apple 로그인       auth_providers
--   4 내 책 첫 사진      예시가 아닌 세션의 사진 등록
--   5 내 되짚어 보기 끝냄  예시가 아닌 세션의 되짚어 보기 완료
--   6 하루 뒤 다시 옴     5의 첫 완료 24시간 뒤에 토큰을 새로 받음(접근 토큰이 1시간짜리라 다시 열면 남는다)
--
-- 읽을 때
--   - 수가 적으면 비율이 한두 명에 크게 흔들린다. 사람 수를 먼저 본다.
--   - 막 시작한 사람은 아직 다음 단계에 갈 시간이 없었을 뿐일 수 있다.
--   - 이미 있던 Apple 계정으로 바뀌며 버려진 게스트(#594)는 3 앞에서 멈춘 사람으로 섞인다. DB로는 가를 수 없다.
--   - 책을 지우면 그 책의 세션과 사진도 사라져, 그 사람은 앞 단계에서 멈춘 것으로 보일 수 있다.
--   - 계정을 지운 사람은 7일 안에 행이 사라져 여기서 빠진다. 사유는 account_deletion_reasons에 따로 남는다.
WITH params AS (
    SELECT
        -- 이날(한국 시각)부터 시작한 사람만. 릴스를 올린 날로 바꾸면 그 뒤에 온 사람만 본다
        timestamptz '2026-01-01 00:00+09' AS since,
        -- 뺄 계정의 users.public_id(본인, 시험 계정). 예: ARRAY['us_abc', 'us_def']::text[]
        ARRAY[]::text[] AS excluded
),
people AS (
    SELECT u.id, u.created_at
    FROM users u, params p
    WHERE u.created_at >= p.since AND u.public_id <> ALL (p.excluded)
),
-- 예시 책 세션. sample_books는 예시를 다시 만들면 바뀌므로 예시 사진의 키(SampleBookService.PHOTO_KEY)로 찾는다
sample_sessions AS (
    SELECT session_id FROM page_images WHERE idempotency_key = 'sample-seosi'
),
sample_done AS (
    SELECT DISTINCT s.user_id
    FROM reading_sessions s
    WHERE s.review_completed_at IS NOT NULL AND s.id IN (SELECT session_id FROM sample_sessions)
),
own_photo AS (
    SELECT DISTINCT i.user_id
    FROM page_images i
    WHERE i.session_id NOT IN (SELECT session_id FROM sample_sessions)
),
own_review AS (
    SELECT s.user_id, min(s.review_completed_at) AS first_at
    FROM reading_sessions s
    WHERE s.review_completed_at IS NOT NULL AND s.id NOT IN (SELECT session_id FROM sample_sessions)
    GROUP BY s.user_id
),
furthest AS (
    SELECT
        p.id,
        CASE
            WHEN r.user_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM refresh_tokens t
                WHERE t.user_id = p.id AND t.created_at >= r.first_at + interval '24 hours'
            ) THEN 6
            WHEN r.user_id IS NOT NULL THEN 5
            WHEN EXISTS (SELECT 1 FROM own_photo o WHERE o.user_id = p.id) THEN 4
            WHEN EXISTS (SELECT 1 FROM auth_providers a WHERE a.user_id = p.id) THEN 3
            WHEN EXISTS (SELECT 1 FROM sample_done d WHERE d.user_id = p.id) THEN 2
            ELSE 1
        END AS step
    FROM people p
    LEFT JOIN own_review r ON r.user_id = p.id
),
steps (step, name) AS (
    VALUES
        (1, '시작함'),
        (2, '예시 체험 끝냄'),
        (3, 'Apple 로그인'),
        (4, '내 책 첫 사진'),
        (5, '내 되짚어 보기 끝냄'),
        (6, '하루 뒤 다시 옴')
),
counted AS (
    SELECT
        s.step,
        s.name,
        count(f.id) FILTER (WHERE f.step >= s.step) AS reached,
        count(f.id) FILTER (WHERE f.step = s.step) AS stopped
    FROM steps s
    LEFT JOIN furthest f ON true
    GROUP BY s.step, s.name
)
SELECT
    step AS "순서",
    name AS "단계",
    reached AS "온 사람",
    round(100.0 * reached / nullif(lag(reached) OVER (ORDER BY step), 0)) AS "앞 단계에서 넘어온 %",
    round(100.0 * reached / nullif(first_value(reached) OVER (ORDER BY step), 0)) AS "시작 대비 %",
    CASE WHEN step < 6 THEN stopped END AS "여기서 멈춘 사람"
FROM counted
ORDER BY step;
