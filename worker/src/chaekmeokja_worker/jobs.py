"""작업 큐. 워커의 SQL은 이 파일에만 둔다(ADR 0011·0012, worker-foundation spec "가져가기"·"완료 쓰기"·"실패 쓰기").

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

Connect = Callable[[], psycopg.Connection]


@dataclass(frozen=True)
class ClaimedJob:
    id: int
    job_type: str
    attempts: int
    # analyze_photo
    image_id: int | None = None
    storage_key: str | None = None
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
SET status = 'failed', updated_at = now()
FROM failed f
WHERE f.job_type = 'analyze_photo' AND p.id = f.image_id
"""

# 2·3. 가져갈 수 있는 것 하나를 집어 임대한다. 두 종류는 같은 순서(run_after, id)로 섞어 가져간다
_CLAIM_ONE = """
WITH next AS (
    SELECT id FROM processing_jobs
    WHERE job_type IN ('analyze_photo', 'embed_highlight')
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
RETURNING storage_key
"""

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

# low_ocr 판정은 워커 분석 폴더. 이 폴더는 늘 ready
_PHOTO_READY = """
UPDATE page_images SET status = 'ready', ocr_confidence = %(ocr_confidence)s, updated_at = now()
WHERE id = %(image_id)s
"""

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
            if job_type == ANALYZE_PHOTO:
                photo = conn.execute(_START_PHOTO, {"image_id": image_id}).fetchone()
                return ClaimedJob(
                    id=job_id,
                    job_type=job_type,
                    attempts=attempts,
                    image_id=image_id,
                    storage_key=photo[0] if photo else None,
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
        """작업 done, 그 사진의 문장을 새 결과로 바꾸고, 사진 ready·ocr_confidence를 한 트랜잭션으로 쓴다.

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
            conn.execute(_PHOTO_READY, {"image_id": job.image_id, "ocr_confidence": result.ocr_confidence})

    def fail(self, job: ClaimedJob, kind: str) -> bool:
        """실패 쓰기. 횟수가 남았으면 작업(과 사진) queued, 다 썼으면 failed. `kind`는 정해진 실패 종류만.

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
