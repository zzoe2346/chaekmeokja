-- QA용 시드: 한 사용자에게 책·세션·사진·문장·해보기·오늘의 복습을 넣는다. 로컬 개발 DB 전용.
--
--   docker exec -i chaekmeokja-postgres-1 psql -U chaekmeokja -d chaekmeokja -v user_id=<users.id> < scripts/dev/qa-seed.sql
--   시험만: -v dry_run=true 를 더하면 끝에서 ROLLBACK 한다.
--
-- 다시 돌려도 된다. 이 시드의 행은 공개 ID가 <접두어>_QaSeed… 이고, 먼저 그 책에 딸린 것을 모두 지우고 다시 넣는다.
-- 시드 책에 앱에서 더한 세션·문장도 함께 지워진다. 오늘의 복습은 오늘 행이 있으면 문장만 시드 문장으로 바꾼다.
-- 문장·책은 모두 지어낸 것이다. 임베딩은 주제별로 만든 가짜 벡터라 연관 있는 문장이 같은 주제끼리 묶인다.
-- 사진 파일은 scripts/dev/qa-seed-photos.sh 가 저장소에 올린다(키 photos/<ph_…>.jpg).

\set ON_ERROR_STOP on
\if :{?user_id}
\else
  \echo 'user_id 가 없습니다: -v user_id=<users.id>'
  \quit
\endif
\if :{?dry_run}
\else
  \set dry_run false
\endif

BEGIN;

-- 대상 사용자와 기준 시각. 날짜는 사용자 시간대(없으면 서버 기본값 Asia/Seoul)
CREATE TEMP TABLE seed_ctx ON COMMIT DROP AS
SELECT u.id AS uid, coalesce(u.time_zone, 'Asia/Seoul') AS tz, now() AS t,
       (now() AT TIME ZONE coalesce(u.time_zone, 'Asia/Seoul'))::date AS today
FROM users u WHERE u.id = :user_id AND u.deleted_at IS NULL;

SELECT count(*) = 1 AS user_ok FROM seed_ctx \gset
\if :user_ok
\else
  \echo '지우지 않은 사용자가 아닙니다. 아무것도 넣지 않았습니다.'
  ROLLBACK;
  \quit
\endif

-- 1. 지난 시드 지우기 ---------------------------------------------------------
CREATE TEMP TABLE old_books ON COMMIT DROP AS
SELECT b.id FROM books b, seed_ctx c WHERE b.user_id = c.uid AND b.public_id LIKE 'bk\_QaSeed%';
CREATE TEMP TABLE old_sessions ON COMMIT DROP AS
SELECT s.id FROM reading_sessions s WHERE s.book_id IN (SELECT id FROM old_books);
CREATE TEMP TABLE old_images ON COMMIT DROP AS
SELECT p.id FROM page_images p WHERE p.session_id IN (SELECT id FROM old_sessions);

DELETE FROM reviews WHERE public_id LIKE 'rv\_QaSeed%';
DELETE FROM action_items WHERE session_id IN (SELECT id FROM old_sessions);  -- action_sources는 FK가 지운다
DELETE FROM action_suggestion_states WHERE session_id IN (SELECT id FROM old_sessions);
DELETE FROM processing_jobs WHERE image_id IN (SELECT id FROM old_images)
   OR highlight_id IN (SELECT id FROM highlights WHERE session_id IN (SELECT id FROM old_sessions));
DELETE FROM highlights WHERE session_id IN (SELECT id FROM old_sessions);    -- 오늘의 복습은 FK가 null로 둔다
UPDATE page_images SET replaced_by = NULL WHERE id IN (SELECT id FROM old_images);
DELETE FROM page_images WHERE id IN (SELECT id FROM old_images);              -- page_sentences·review_drafts는 FK가 지운다
DELETE FROM reading_sessions WHERE id IN (SELECT id FROM old_sessions);
DELETE FROM books WHERE id IN (SELECT id FROM old_books);

-- 2. 넣을 것 ------------------------------------------------------------------
-- 책 6권: 읽는 중 4권(문장 6·3·2·0개), 다 읽은 책 2권
CREATE TEMP TABLE seed_books (n int, title text, author text, status text, added_days int) ON COMMIT DROP;
INSERT INTO seed_books VALUES
 (1, '물결 아래의 도서관', '한서윤', 'reading', 20),
 (2, '느린 아침의 기술', '박도현', 'reading', 10),
 (3, '작은 숲을 걷는 법', '이하람', 'reading', 3),
 (4, '겨울 정원 일지', '최유진', 'reading', 4),
 (5, '바다를 건너는 편지', '정민우', 'finished', 400),
 (6, '오래된 지도의 여백', NULL, 'finished', 60);

-- 세션: 시작이 기준 시각에서 몇 분 전인지, 읽은 분
CREATE TEMP TABLE seed_sessions (n int, book_n int, ago interval, minutes int) ON COMMIT DROP;
INSERT INTO seed_sessions VALUES
 (1, 1, interval '3 hours', 40),     -- 오늘
 (2, 1, interval '1 day 2 hours', 35), -- 어제
 (3, 1, interval '5 days', 50),       -- 며칠 전
 (4, 2, interval '3 days', 25),
 (5, 3, interval '2 hours', 30),      -- 오늘, 해보기 고르기 남음(이어서 하기)
 (6, 4, interval '2 days', 20),       -- 사진 없이 끝남
 (7, 5, interval '1 year 12 days', 45), -- 작년
 (8, 6, interval '40 days', 30);

-- 사진: 쪽수 null은 쪽수 없는 사진
CREATE TEMP TABLE seed_photos (n int, session_n int, shot_order int, page_number int) ON COMMIT DROP;
INSERT INTO seed_photos VALUES
 (1, 1, 1, 128), (2, 1, 2, 131), (3, 2, 1, 94), (4, 3, 1, NULL),
 (5, 4, 1, 47), (6, 5, 1, 12), (7, 7, 1, 203), (8, 8, 1, NULL);

-- 문장: sents는 페이지 문장(여러 개면 여러 문장 문장), manual은 직접 입력. theme은 가짜 임베딩 주제
CREATE TEMP TABLE seed_hls (n int, photo_n int, mark_type text, sents text[], edited text, theme int) ON COMMIT DROP;
INSERT INTO seed_hls VALUES
 (1, 1, 'highlighter', ARRAY['조용한 방에서야 비로소 내 생각의 목소리가 들렸다.'], NULL, 0),
 (2, 1, 'underline', ARRAY[
    '서가 사이를 오래 걷다 보면 책들이 서로 말을 거는 것처럼 느껴진다.',
    '한 권이 다른 한 권의 질문에 대답하고, 그 대답이 또 다른 책의 첫 문장이 된다.',
    '그래서 도서관은 책을 모아 둔 곳이 아니라, 끝나지 않는 대화를 모아 둔 곳이라고 나는 믿게 되었다.'], NULL, 1),
 (3, 2, 'highlighter', ARRAY['기억은 사라지지 않고 다만 자리를 옮길 뿐이다.'], NULL, 1),
 (4, 3, 'manual', NULL, NULL, 1),
 (5, 3, 'highlighter', ARRAY['물은 낮은 곳을 탓하지 않는다.'], NULL, 0),
 (6, 4, 'underline', ARRAY['적어 두지 않은 하루는 생각보다 빨리 흐려진다.'], NULL, 1),
 (7, 5, 'highlighter', ARRAY['아침을 서두르지 않는 사람은 하루 전체를 조금 덜 서두른다.'], NULL, 0),
 (8, 5, 'highlighter', ARRAY['커피가 식는 속도에 맞춰 생각을 정리해 보라.'], '커피가 식는 속도에 맞춰 생각을 천천히 정리해 보라.', 0),
 (9, 5, 'underline', ARRAY['창문을 여는 일은 하루에게 먼저 인사하는 일이다.'], NULL, 0),
 (10, 6, 'highlighter', ARRAY['숲에서는 길을 잃어도 괜찮다. 나무들이 천천히 방향을 알려 주니까.'], NULL, 3),
 (11, 6, 'underline', ARRAY['발밑의 이끼를 보려면 걸음을 반으로 줄여야 한다.'], NULL, 0),
 (12, 7, 'highlighter', ARRAY[
    '편지는 쓰는 사람의 시간과 읽는 사람의 시간을 잇는 다리다.',
    '바다 건너에서 도착한 종이는 이미 몇 주 전의 마음을 싣고 오지만, 펼치는 순간 그 마음은 지금의 것이 된다.',
    '그래서 나는 답장을 서두르지 않는다. 내가 보낸 말도 언젠가 누군가의 오늘이 될 테니까.'], NULL, 2),
 (13, 7, 'underline', ARRAY['멀리 있는 사람을 생각하면 가까운 사람에게 더 다정해진다.'], NULL, 2),
 (14, 8, 'highlighter', ARRAY['지도의 빈칸은 모르는 곳이 아니라 아직 걸어 보지 않은 곳이다.'], NULL, 1),
 (15, 8, 'manual', NULL, NULL, 2);
-- 직접 입력 문장의 글
CREATE TEMP TABLE seed_manual (n int, text text) ON COMMIT DROP;
INSERT INTO seed_manual VALUES
 (4, '책장을 덮고 나서도 남는 문장이 있다면, 그건 이미 내 것이 된 문장이다.'),
 (15, '오래 간직한 말일수록 꺼내 쓸 때 조심스럽다.');

-- 해보기: 해볼 것(todo) 3, 해본 것(done) 2, 그리고 이어서 하기 세션의 제안(proposed) 3
CREATE TEMP TABLE seed_actions (n int, session_n int, slot int, status text, content text, saved_ago interval, done_ago interval, sources int[]) ON COMMIT DROP;
INSERT INTO seed_actions VALUES
 (1, 2, 1, 'todo', '오늘 떠오른 생각 하나를 잠들기 전에 세 줄로 적어 보기', interval '1 day', NULL, ARRAY[4]),
 (2, 2, 2, 'todo', '자주 가는 길 대신 낮은 곳으로 난 길을 골라 천천히 걸어 보기', interval '1 day', NULL, ARRAY[5]),
 (3, 4, 1, 'todo', '내일 아침 휴대폰을 보기 전에 창문부터 열기', interval '3 days', NULL, ARRAY[7, 9]),
 (4, 7, 1, 'done', '멀리 사는 친구에게 손으로 쓴 짧은 편지 보내기', interval '1 year 12 days', interval '360 days', ARRAY[12, 13]),
 (5, 8, 1, 'done', '동네 지도에서 한 번도 안 가 본 골목 하나 찾아 걸어 보기', interval '40 days', interval '35 days', ARRAY[14]),
 (6, 5, 1, 'proposed', '이번 주말 가까운 산책길에서 이끼나 작은 풀을 세 가지 찾아보기', NULL, NULL, ARRAY[11]),
 (7, 5, 2, 'proposed', '길을 정하지 않고 20분 동안 발길 닿는 대로 걸어 보기', NULL, NULL, ARRAY[10]),
 (8, 5, 3, 'proposed', '걷는 속도를 평소의 반으로 줄이고 보이는 것을 적어 보기', NULL, NULL, ARRAY[10, 11]);

-- 3. 넣기 ---------------------------------------------------------------------
INSERT INTO books (public_id, user_id, title, author, title_key, author_key, status, last_read_at, created_at, updated_at)
SELECT 'bk_QaSeed' || lpad(b.n::text, 14, '0'), c.uid, b.title, b.author,
       lower(btrim(normalize(b.title, NFC))), coalesce(lower(btrim(normalize(b.author, NFC))), ''), b.status,
       (SELECT max(c.t - s.ago) FROM seed_sessions s WHERE s.book_n = b.n),
       c.t - make_interval(days => b.added_days), c.t
FROM seed_books b, seed_ctx c;

INSERT INTO reading_sessions (public_id, user_id, book_id, status, started_at, ended_at, ended_reason,
                              photo_count, review_completed_at, created_at, updated_at)
SELECT 'se_QaSeed' || lpad(s.n::text, 14, '0'), c.uid, bk.id, 'done', c.t - s.ago,
       c.t - s.ago + make_interval(mins => s.minutes), 'user',
       (SELECT count(*) FROM seed_photos p WHERE p.session_n = s.n),
       CASE WHEN EXISTS (SELECT 1 FROM seed_photos p WHERE p.session_n = s.n)
            THEN c.t - s.ago + make_interval(mins => s.minutes + 8) END,
       c.t - s.ago, c.t - s.ago + make_interval(mins => s.minutes + 8)
FROM seed_sessions s, seed_ctx c, books bk
WHERE bk.public_id = 'bk_QaSeed' || lpad(s.book_n::text, 14, '0');

INSERT INTO page_images (public_id, user_id, session_id, shot_order, page_number, status, storage_key, content_type,
                         byte_size, blur_score, ocr_confidence, idempotency_key, request_hash, uploaded_at, created_at, updated_at)
SELECT 'ph_QaSeed' || lpad(p.n::text, 14, '0'), c.uid, rs.id, p.shot_order, p.page_number, 'ready',
       'photos/ph_QaSeed' || lpad(p.n::text, 14, '0') || '.jpg', 'image/jpeg', 120000, 0.82, 0.91,
       'qa-seed-photo-' || p.n, 'qa-seed', rs.started_at + make_interval(mins => 5 * p.shot_order),
       rs.started_at + make_interval(mins => 5 * p.shot_order), rs.started_at + make_interval(mins => 5 * p.shot_order)
FROM seed_photos p, seed_ctx c, reading_sessions rs
WHERE rs.public_id = 'se_QaSeed' || lpad(p.session_n::text, 14, '0');

-- 문장마다 페이지 안 첫 문장 번호(사진마다 0번은 앞 문맥 문장)
CREATE TEMP TABLE seed_hl_idx ON COMMIT DROP AS
SELECT h.n, 1 + coalesce(sum(coalesce(cardinality(h.sents), 0)) OVER (PARTITION BY h.photo_n ORDER BY h.n
         ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING), 0) AS start_idx
FROM seed_hls h;

INSERT INTO page_sentences (image_id, idx, raw_text, mark_type, mark_group, mark_detected_by, created_at)
SELECT pi.id, 0, '그날의 공기는 유난히 맑았고, 나는 오래 미뤄 둔 책을 다시 펼쳤다.', NULL, NULL, NULL, pi.created_at
FROM seed_photos p JOIN page_images pi ON pi.public_id = 'ph_QaSeed' || lpad(p.n::text, 14, '0')
UNION ALL
SELECT pi.id, x.start_idx + s.ord - 1, s.sent, h.mark_type, h.n, 'opencv', pi.created_at
FROM seed_hls h
JOIN seed_hl_idx x ON x.n = h.n
JOIN page_images pi ON pi.public_id = 'ph_QaSeed' || lpad(h.photo_n::text, 14, '0')
CROSS JOIN LATERAL unnest(h.sents) WITH ORDINALITY AS s(sent, ord)
WHERE h.sents IS NOT NULL;

INSERT INTO highlights (public_id, user_id, session_id, image_id, book_id, sentence_start_idx, sentence_end_idx,
                        sentence_count, text, edited_text, edit_method, mark_type, detected_by, review_status,
                        text_version, embedding, embedding_model, embedded_text_version, created_at, updated_at)
SELECT 'hl_QaSeed' || lpad(h.n::text, 14, '0'), c.uid, rs.id, pi.id, rs.book_id,
       CASE WHEN h.sents IS NOT NULL THEN x.start_idx END,
       CASE WHEN h.sents IS NOT NULL THEN x.start_idx + cardinality(h.sents) - 1 END,
       coalesce(cardinality(h.sents), 1),
       coalesce(array_to_string(h.sents, ' '), m.text),
       h.edited, CASE WHEN h.edited IS NOT NULL THEN 'manual' END,
       h.mark_type, CASE WHEN h.mark_type = 'manual' THEN 'user' ELSE 'opencv' END, 'confirmed',
       CASE WHEN h.edited IS NOT NULL THEN 2 ELSE 1 END,
       -- 가짜 임베딩: 주제 축 1 + 문장마다 다른 작은 흔들림. 같은 주제끼리 점수가 높다
       (SELECT array_agg(((CASE WHEN i % 4 = h.theme THEN 1.0 ELSE 0.0 END) + 0.25 * sin(i * (h.n + 1)))::real ORDER BY i)
        FROM generate_series(0, 1023) i)::vector,
       'voyage-3.5-lite', CASE WHEN h.edited IS NOT NULL THEN 2 ELSE 1 END,
       rs.review_completed_at - make_interval(mins => 16 - h.n), rs.review_completed_at - make_interval(mins => 16 - h.n)
FROM seed_hls h
JOIN seed_hl_idx x ON x.n = h.n
LEFT JOIN seed_manual m ON m.n = h.n
JOIN page_images pi ON pi.public_id = 'ph_QaSeed' || lpad(h.photo_n::text, 14, '0')
JOIN reading_sessions rs ON rs.id = pi.session_id
CROSS JOIN seed_ctx c;

-- 해보기 제안 상태: 해보기를 고른 세션은 finished, 이어서 하기 세션은 generated
INSERT INTO action_suggestion_states (session_id, user_id, status, attempt, generated_at, regenerations_used,
                                      llm_calls_used, created_at, updated_at)
SELECT rs.id, c.uid, CASE WHEN bool_or(a.status = 'proposed') THEN 'generated' ELSE 'finished' END, 1,
       rs.review_completed_at + interval '1 minute', 0, 1, rs.review_completed_at, rs.review_completed_at + interval '2 minutes'
FROM seed_actions a
JOIN reading_sessions rs ON rs.public_id = 'se_QaSeed' || lpad(a.session_n::text, 14, '0')
CROSS JOIN seed_ctx c
GROUP BY rs.id, c.uid, rs.review_completed_at;

INSERT INTO action_items (public_id, user_id, session_id, book_id, slot, status, content, original_content,
                          saved_at, done_at, created_at, updated_at)
SELECT 'ac_QaSeed' || lpad(a.n::text, 14, '0'), c.uid, rs.id, rs.book_id, a.slot, a.status, a.content, a.content,
       c.t - a.saved_ago, c.t - a.done_ago, rs.review_completed_at + interval '1 minute',
       coalesce(c.t - a.done_ago, c.t - a.saved_ago, rs.review_completed_at + interval '1 minute')
FROM seed_actions a
JOIN reading_sessions rs ON rs.public_id = 'se_QaSeed' || lpad(a.session_n::text, 14, '0')
CROSS JOIN seed_ctx c;

INSERT INTO action_sources (action_id, highlight_id, position)
SELECT ai.id, hl.id, s.ord
FROM seed_actions a
JOIN action_items ai ON ai.public_id = 'ac_QaSeed' || lpad(a.n::text, 14, '0')
CROSS JOIN LATERAL unnest(a.sources) WITH ORDINALITY AS s(hl_n, ord)
JOIN highlights hl ON hl.public_id = 'hl_QaSeed' || lpad(s.hl_n::text, 14, '0');

-- 오늘의 복습: 오늘(사용자 시간대) 행. 이미 있으면 문장만 바꾼다. 작년 편지 문장
INSERT INTO reviews (public_id, user_id, highlight_id, review_date, created_at, updated_at)
SELECT 'rv_QaSeed' || lpad('1', 14, '0'), c.uid, hl.id, c.today, c.t, c.t
FROM seed_ctx c JOIN highlights hl ON hl.public_id = 'hl_QaSeed' || lpad('12', 14, '0')
ON CONFLICT (user_id, review_date) DO UPDATE SET highlight_id = EXCLUDED.highlight_id, updated_at = EXCLUDED.updated_at;

-- 4. 넣은 수 ------------------------------------------------------------------
SELECT 'books' AS tbl, count(*) FROM books WHERE public_id LIKE 'bk\_QaSeed%'
UNION ALL SELECT 'reading_sessions', count(*) FROM reading_sessions WHERE public_id LIKE 'se\_QaSeed%'
UNION ALL SELECT 'page_images', count(*) FROM page_images WHERE public_id LIKE 'ph\_QaSeed%'
UNION ALL SELECT 'page_sentences', count(*) FROM page_sentences WHERE image_id IN (SELECT id FROM page_images WHERE public_id LIKE 'ph\_QaSeed%')
UNION ALL SELECT 'highlights', count(*) FROM highlights WHERE public_id LIKE 'hl\_QaSeed%'
UNION ALL SELECT 'action_suggestion_states', count(*) FROM action_suggestion_states WHERE session_id IN (SELECT id FROM reading_sessions WHERE public_id LIKE 'se\_QaSeed%')
UNION ALL SELECT 'action_items', count(*) FROM action_items WHERE public_id LIKE 'ac\_QaSeed%'
UNION ALL SELECT 'action_sources', count(*) FROM action_sources WHERE action_id IN (SELECT id FROM action_items WHERE public_id LIKE 'ac\_QaSeed%')
UNION ALL SELECT 'reviews (today)', count(*) FROM reviews r, seed_ctx c WHERE r.user_id = c.uid AND r.review_date = c.today
  AND r.highlight_id IN (SELECT id FROM highlights WHERE public_id LIKE 'hl\_QaSeed%');

\if :dry_run
  ROLLBACK;
  \echo 'dry_run: 되돌렸습니다.'
\else
  COMMIT;
\endif
