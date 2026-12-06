"""작업 큐. 워커의 SQL은 이 파일에만 둔다(ADR 0011·0012).

- 시각은 모두 DB now()로 정하고 비교한다. 워커 시계를 SQL 인자로 넘기지 않는다(위험: 시간).
- 가져갈 때 받은 attempts가 내 시도 번호다. 완료·실패 쓰기는 그 번호가 그대로일 때만 쓴다.
  0행이면 다른 워커가 다시 가져갔거나 작업 행이 지워진 것이라 트랜잭션째 되돌린다(에러가 아니다).
- 서버의 JobQueue(ADR 0004)와 같은 일을 하는 워커 쪽 짝이다. 서로 코드를 가져다 쓰지 않는다.
"""

from __future__ import annotations

from collections.abc import Callable, Iterator
from contextlib import contextmanager
from dataclasses import dataclass

import psycopg
from psycopg.types.json import Jsonb

from chaekmeokja_worker.analyzer import AnalysisResult
from chaekmeokja_worker.config import Settings

ANALYZE_PHOTO = "analyze_photo"
EMBED_HIGHLIGHT = "embed_highlight"
RANK_PHOTO = "rank_photo"

Connect = Callable[[], psycopg.Connection]


@dataclass(frozen=True)
class ClaimedJob:
    id: int
    job_type: str
    attempts: int
    # analyze_photo
    image_id: int | None = None
    storage_key: str | None = None
    client_ocr: dict | None = None  # 앱이 보낸 기기 OCR(`page_images.client_ocr`). 분석기가 다시 검사한다
    # rank_photo: 그 사진의 페이지 문장 글, idx 순(0부터)
    texts: tuple[str, ...] = ()
    # embed_highlight
    highlight_id: int | None = None
    text: str | None = None
    text_version: int | None = None
    deleted: bool = False


# 1. 임대가 끝났는데 횟수를 다 쓴 작업을 끝낸다(ADR 0011 "감시 배치는 따로 없다")
_EXPIRE_EXHAUSTED = """
WITH expired AS (
    SELECT id FROM processing_jobs
    WHERE status = 'processing' AND locked_until <= now() AND attempts >= %(max_attempts)s
    FOR UPDATE SKIP LOCKED
), failed AS (
    UPDATE processing_jobs j
    SET status = 'failed', last_error = 'lease_expired', locked_until = NULL, updated_at = now()
    FROM expired e
    WHERE j.id = e.id
    RETURNING j.job_type, j.image_id
)
UPDATE page_images p
SET status = CASE WHEN f.job_type = 'analyze_photo' THEN 'failed' ELSE p.status END,
    rank_status = CASE WHEN f.job_type = 'rank_photo' THEN 'done' ELSE p.rank_status END,
    updated_at = now()
FROM failed f
WHERE f.job_type IN ('analyze_photo', 'rank_photo') AND p.id = f.image_id
"""

# 2·3. 가져갈 수 있는 것 하나를 집어 임대한다. 두 종류는 같은 순서(run_after, id)로 섞어 가져간다
_CLAIM_ONE = """
WITH next AS (
    SELECT id FROM processing_jobs
    WHERE job_type IN ('analyze_photo', 'embed_highlight', 'rank_photo')
      AND ((status = 'queued' AND run_after <= now())
        OR (status = 'processing' AND locked_until <= now() AND attempts < %(max_attempts)s))
    ORDER BY run_after, id
    LIMIT 1
    FOR UPDATE SKIP LOCKED
)
UPDATE processing_jobs j
SET status = 'processing',
    attempts = j.attempts + 1,
    locked_until = now() + make_interval(secs => %(lease)s),
    updated_at = now()
FROM next
WHERE j.id = next.id
RETURNING j.id, j.job_type, j.attempts, j.image_id, j.highlight_id
"""

_START_PHOTO = """
UPDATE page_images SET status = 'processing', updated_at = now()
WHERE id = %(image_id)s
RETURNING storage_key, client_ocr
"""

_READ_SENTENCES = "SELECT raw_text FROM page_sentences WHERE image_id = %(image_id)s ORDER BY idx"

_READ_HIGHLIGHT = """
SELECT coalesce(edited_text, text), text_version, deleted_at IS NOT NULL
FROM highlights WHERE id = %(highlight_id)s
"""

# 완료·실패 쓰기는 모두 시도 번호가 그대로일 때만(ADR 0011)
_FINISH_JOB = """
UPDATE processing_jobs SET status = 'done', locked_until = NULL, updated_at = now()
WHERE id = %(id)s AND attempts = %(attempts)s AND status = 'processing'
"""

# 다시 처리해도 문장이 겹치지 않게 지우고 새로 넣는다(문장 수가 줄어도 옛 행이 남지 않는다)
_DELETE_SENTENCES = "DELETE FROM page_sentences WHERE image_id = %(image_id)s"

_INSERT_SENTENCE = """
INSERT INTO page_sentences (image_id, idx, raw_text, bbox, llm_rank, llm_prompt_version,
                            mark_type, mark_group, mark_detected_by, created_at)
VALUES (%(image_id)s, %(idx)s, %(raw_text)s, %(bbox)s, %(llm_rank)s, %(llm_prompt_version)s,
        %(mark_type)s, %(mark_group)s, %(mark_detected_by)s, now())
"""

# ready, 또는 분석기가 글자를 잘 못 읽었다고 하면 low_ocr(P-REV-03). 추천은 고르지 않는다(사용자가 누를 때 rank_photo)
_PHOTO_DONE = """
UPDATE page_images SET status = %(status)s, ocr_confidence = %(ocr_confidence)s, updated_at = now()
WHERE id = %(image_id)s
"""

# 추천 순위 쓰기. 다시 해도 같도록 먼저 비우고 고른 것만 채운다
_CLEAR_RANKS = """
UPDATE page_sentences SET llm_rank = NULL, llm_prompt_version = NULL WHERE image_id = %(image_id)s
"""

_WRITE_RANK = """
UPDATE page_sentences SET llm_rank = %(llm_rank)s, llm_prompt_version = %(llm_prompt_version)s
WHERE image_id = %(image_id)s AND idx = %(idx)s
"""

_RANK_DONE = "UPDATE page_images SET rank_status = 'done', updated_at = now() WHERE id = %(image_id)s"

# 실패 쓰기. 횟수가 남았으면 간격 뒤 다시 대기, 다 썼으면 끝(P-JOB-02)
_RETRY_JOB = """
UPDATE processing_jobs
SET status = 'queued', run_after = now() + make_interval(secs => %(delay)s), locked_until = NULL,
    last_error = %(kind)s, updated_at = now()
WHERE id = %(id)s AND attempts = %(attempts)s AND status = 'processing'
"""

_FAIL_JOB = """
UPDATE processing_jobs SET status = 'failed', locked_until = NULL, last_error = %(kind)s, updated_at = now()
WHERE id = %(id)s AND attempts = %(attempts)s AND status = 'processing'
"""

# 임베딩 결과. 읽은 글 버전이 그대로이고 지우지 않은 문장에만 쓴다. 0행이어도 작업은 done(새 글은 새 작업이 맡는다)
_WRITE_EMBEDDING = """
UPDATE highlights
SET embedding = %(vector)s::vector, embedding_model = %(model)s, embedded_text_version = %(text_version)s
WHERE id = %(highlight_id)s AND text_version = %(text_version)s AND deleted_at IS NULL
"""

# 임베딩 재시도: 같은 문장에 기다리는 queued 작업이 있으면 되돌리지 않는다(ux_processing_jobs_embed_queued)
_RETRY_EMBED_JOB = """
UPDATE processing_jobs j
SET status = 'queued', run_after = now() + make_interval(secs => %(delay)s), locked_until = NULL,
    last_error = %(kind)s, updated_at = now()
WHERE j.id = %(id)s AND j.attempts = %(attempts)s AND j.status = 'processing'
  AND NOT EXISTS (
      SELECT 1 FROM processing_jobs w
      WHERE w.highlight_id = j.highlight_id AND w.job_type = 'embed_highlight' AND w.status = 'queued'
  )
"""

_PHOTO_STATUS = "UPDATE page_images SET status = %(status)s, updated_at = now() WHERE id = %(image_id)s"


class _NotMine(Exception):
    """시도 번호 조건이 0행. 트랜잭션째 되돌리려고 낸다(에러가 아니다)."""


class JobQueue:
    """워커 하나의 큐. 연결 하나를 들고 쓰고, 끊기면 다음 호출에서 다시 연결한다."""

    def __init__(self, connect: Connect | str, settings: Settings):
        if callable(connect):
            self._connect = connect
        else:
            conninfo = connect
            self._connect = lambda: psycopg.connect(conninfo, autocommit=True)
        self._settings = settings
        self._conn: psycopg.Connection | None = None

    def close(self) -> None:
        if self._conn is not None:
            conn, self._conn = self._conn, None
            conn.close()

    @contextmanager
    def _transaction(self) -> Iterator[psycopg.Connection]:
        """한 트랜잭션. 예외가 나면 되돌리고, 연결이 깨졌으면 버려 다음에 새로 연결한다."""
        if self._conn is None or self._conn.closed:
            self._conn = self._connect()
            self._conn.autocommit = True
        conn = self._conn
        try:
            with conn.transaction():
                yield conn
        except psycopg.OperationalError:
            self.close()
            raise

    def claim(self) -> ClaimedJob | None:
        """가져갈 작업 하나를 임대로 가져간다. 없으면 None. 한 트랜잭션에서 하고 커밋한다."""
        params = {"max_attempts": self._settings.max_attempts, "lease": self._settings.job_lease_seconds}
        with self._transaction() as conn:
            conn.execute(_EXPIRE_EXHAUSTED, params)
            row = conn.execute(_CLAIM_ONE, params).fetchone()
            if row is None:
                return None
            job_id, job_type, attempts, image_id, highlight_id = row
            if job_type == RANK_PHOTO:
                texts = tuple(r[0] for r in conn.execute(_READ_SENTENCES, {"image_id": image_id}).fetchall())
                return ClaimedJob(id=job_id, job_type=job_type, attempts=attempts, image_id=image_id, texts=texts)
            if job_type == ANALYZE_PHOTO:
                photo = conn.execute(_START_PHOTO, {"image_id": image_id}).fetchone()
                return ClaimedJob(
                    id=job_id,
                    job_type=job_type,
                    attempts=attempts,
                    image_id=image_id,
                    storage_key=photo[0] if photo else None,
                    client_ocr=photo[1] if photo else None,
                )
            highlight = conn.execute(_READ_HIGHLIGHT, {"highlight_id": highlight_id}).fetchone()
            text, version, deleted = highlight if highlight else (None, None, True)
            return ClaimedJob(
                id=job_id,
                job_type=job_type,
                attempts=attempts,
                highlight_id=highlight_id,
                text=text,
                text_version=version,
                deleted=deleted,
            )

    def complete_analyze(self, job: ClaimedJob, result: AnalysisResult) -> bool:
        """작업 done, 그 사진의 문장을 새 결과로 바꾸고, 사진 ready(또는 low_ocr)·ocr_confidence를 한 트랜잭션으로 쓴다.

        시도 번호가 내 것이 아니면(다른 워커가 다시 가져갔거나 작업 행이 지워짐) 아무것도 쓰지 않고 False.
        DB 예외는 되돌린 뒤 그대로 낸다.
        """
        try:
            self._complete_analyze(job, result)
        except _NotMine:
            return False
        return True

    def _complete_analyze(self, job: ClaimedJob, result: AnalysisResult) -> None:
        with self._transaction() as conn:
            if conn.execute(_FINISH_JOB, {"id": job.id, "attempts": job.attempts}).rowcount == 0:
                raise _NotMine
            conn.execute(_DELETE_SENTENCES, {"image_id": job.image_id})
            if result.sentences:
                with conn.cursor() as cur:
                    cur.executemany(
                        _INSERT_SENTENCE,
                        [
                            {
                                "image_id": job.image_id,
                                "idx": idx,
                                "raw_text": s.raw_text,
                                "bbox": Jsonb(s.bbox) if s.bbox is not None else None,
                                "llm_rank": s.llm_rank,
                                "llm_prompt_version": s.llm_prompt_version,
                                "mark_type": s.mark_type,
                                "mark_group": s.mark_group,
                                "mark_detected_by": s.mark_detected_by,
                            }
                            for idx, s in enumerate(result.sentences)
                        ],
                    )
            conn.execute(
                _PHOTO_DONE,
                {
                    "image_id": job.image_id,
                    "status": "low_ocr" if result.low_ocr else "ready",
                    "ocr_confidence": result.ocr_confidence,
                },
            )

    def complete_rank(self, job: ClaimedJob, ranks: list[int], prompt_version: str | None = None) -> bool:
        """작업 done, 그 사진 문장의 추천 순위를 `ranks`(문장 번호, 중요한 순서)로 바꾸고 추천 상태 done.

        한 트랜잭션으로 쓴다.
        `ranks`가 비면 순위 없이 끝난다(추천 없음). 시도 번호가 내 것이 아니면 아무것도 쓰지 않고 False.
        """
        try:
            with self._transaction() as conn:
                if conn.execute(_FINISH_JOB, {"id": job.id, "attempts": job.attempts}).rowcount == 0:
                    raise _NotMine
                conn.execute(_CLEAR_RANKS, {"image_id": job.image_id})
                if ranks:
                    with conn.cursor() as cur:
                        cur.executemany(
                            _WRITE_RANK,
                            [
                                {
                                    "image_id": job.image_id,
                                    "idx": idx,
                                    "llm_rank": position + 1,
                                    "llm_prompt_version": prompt_version,
                                }
                                for position, idx in enumerate(ranks)
                            ],
                        )
                conn.execute(_RANK_DONE, {"image_id": job.image_id})
        except _NotMine:
            return False
        return True

    def fail(self, job: ClaimedJob, kind: str) -> bool:
        """실패 쓰기. 횟수가 남았으면 작업(과 사진) queued, 다 썼으면 failed. `kind`는 정해진 실패 종류만.

        rank_photo는 사진 상태를 건드리지 않는다. 다 썼으면 추천 상태만 done(추천 없음).

        시도 번호가 내 것이 아니면 아무것도 쓰지 않고 False. DB 예외는 되돌린 뒤 그대로 낸다.
        """
        try:
            self._fail(job, kind)
        except _NotMine:
            return False
        return True

    def _fail(self, job: ClaimedJob, kind: str) -> None:
        params = {"id": job.id, "attempts": job.attempts, "kind": kind}
        retry = job.attempts < self._settings.max_attempts
        if retry and job.job_type == EMBED_HIGHLIGHT:
            self._fail_embed_retry(job, kind)
            return
        with self._transaction() as conn:
            if retry:
                written = conn.execute(_RETRY_JOB, {**params, "delay": self._settings.retry_delay(job.attempts)})
            else:
                written = conn.execute(_FAIL_JOB, params)
            if written.rowcount == 0:
                raise _NotMine
            if job.job_type == ANALYZE_PHOTO:
                status = "queued" if retry else "failed"
                conn.execute(_PHOTO_STATUS, {"status": status, "image_id": job.image_id})
            elif job.job_type == RANK_PHOTO and not retry:
                # 마지막 실패: 추천 없이 조용히 끝낸다(P-JOB-03). 문장은 그대로다
                conn.execute(_RANK_DONE, {"image_id": job.image_id})

    def complete_embed(self, job: ClaimedJob, vector: list[float] | None, model: str | None = None) -> bool:
        """작업 done과 문장 임베딩을 한 트랜잭션으로 쓴다. `vector`가 None이면(지운 문장) 작업만 done.

        시도 번호가 내 것이 아니면 아무것도 쓰지 않고 False. DB 예외는 되돌린 뒤 그대로 낸다.
        """
        try:
            with self._transaction() as conn:
                if conn.execute(_FINISH_JOB, {"id": job.id, "attempts": job.attempts}).rowcount == 0:
                    raise _NotMine
                if vector is not None:
                    conn.execute(
                        _WRITE_EMBEDDING,
                        {
                            "vector": _vector_literal(vector),
                            "model": model or self._settings.embed_model,
                            "text_version": job.text_version,
                            "highlight_id": job.highlight_id,
                        },
                    )
        except _NotMine:
            return False
        return True

    def _fail_embed_retry(self, job: ClaimedJob, kind: str) -> None:
        """임베딩 재시도. 같은 문장에 기다리는 작업이 있으면 내 작업을 done으로 끝낸다.

        기다리는 작업은 재시도 조건으로 0행이 되거나, 조건을 본 뒤 서버가 넣어 유니크 위반으로 드러난다.
        """
        params = {
            "id": job.id,
            "attempts": job.attempts,
            "kind": kind,
            "delay": self._settings.retry_delay(job.attempts),
        }
        try:
            with self._transaction() as conn:
                if conn.execute(_RETRY_EMBED_JOB, params).rowcount == 1:
                    return
        except psycopg.errors.UniqueViolation:
            # 조건을 본 뒤 서버가 같은 문장의 queued 작업을 넣었다(23505). 되돌린 뒤 done으로
            pass
        with self._transaction() as conn:
            if conn.execute(_FINISH_JOB, {"id": job.id, "attempts": job.attempts}).rowcount == 0:
                raise _NotMine


def _vector_literal(vector: list[float]) -> str:
    """pgvector 글 표기 `[x,y,…]`."""
    return "[" + ",".join(repr(float(v)) for v in vector) + "]"
