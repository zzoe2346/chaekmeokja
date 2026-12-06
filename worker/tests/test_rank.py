"""AI 추천을 버튼으로 받기(rank_photo).

- 분석은 문장·표시만 저장하고 사진을 ready로 쓴다. 추천을 고르지 않는다(LLM 호출 없음, 추천 상태 `none`).
- 사용자가 누르면 서버가 `rank_status = pending`과 `rank_photo` 작업을 남긴다(여기서는 그 행을 직접 넣는다).
- `rank_photo`는 DB의 문장 글(idx 순)로 순위를 골라 `page_sentences.llm_rank`를 채우고 `rank_status = done`.
- LLM은 가짜(`FakeLlm`)다. 밖으로 부르지 않는다.
"""

from __future__ import annotations

import itertools
from collections.abc import Callable, Iterator

import psycopg
import pytest
from psycopg.rows import dict_row
from support.client_ocr import book_page_with_ocr
from support.db import (
    insert_analyze_job,
    insert_page_sentences,
    insert_photo,
    job_row,
    page_sentence_rows,
    photo_row,
    set_job_times,
)
from support.storage import put_photo, s3_env

from chaekmeokja_worker.analysis.analyzers import OcrOnlyAnalyzer, with_ranks
from chaekmeokja_worker.analysis.llm import RANK_PROMPT_VERSION, LlmFailed
from chaekmeokja_worker.analyzer import is_valid
from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

_keys = itertools.count(1)


class FakeLlm:
    """`rank`가 받은 글을 남기고 정한 답(또는 실패)을 준다."""

    def __init__(self, ranks: list[int] | None = None, *, fail: str | None = None, available: bool = True):
        self.ranks = ranks or []
        self.fail = fail
        self.available = available
        self.calls: list[list[str]] = []

    def rank(self, texts: list[str]) -> list[int]:
        self.calls.append(list(texts))
        if self.fail:
            raise LlmFailed(self.fail)
        return self.ranks


@pytest.fixture
def make_worker(db_conninfo: str, make_settings: Callable[..., object], seaweedfs) -> Iterator[Callable[..., Worker]]:
    queues: list[JobQueue] = []

    def build(llm: FakeLlm, analyzer: str = "TwoSentencesAnalyzer") -> Worker:
        settings = make_settings({**s3_env(seaweedfs), "WORKER_ANALYZER": f"support.analyzers:{analyzer}"})
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue, llm=llm)

    yield build
    for queue in queues:
        queue.close()


def stored_photo(db, seaweedfs) -> int:
    key = f"photos/rank/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    return insert_photo(db, status="queued", storage_key=key)


def rank_jobs(conn: psycopg.Connection, image_id: int) -> list[dict]:
    with conn.cursor(row_factory=dict_row) as cur:
        return cur.execute(
            "SELECT * FROM processing_jobs WHERE job_type = 'rank_photo' AND image_id = %s ORDER BY id", (image_id,)
        ).fetchall()


def insert_rank_job(conn: psycopg.Connection, image_id: int) -> int:
    return conn.execute(
        """
        INSERT INTO processing_jobs (job_type, image_id, status, attempts, run_after, created_at, updated_at)
        VALUES ('rank_photo', %s, 'queued', 0, now() - interval '1 second', now(), now()) RETURNING id
        """,
        (image_id,),
    ).fetchone()[0]


def ready_photo_waiting_rank(conn: psycopg.Connection, texts: list[str]) -> tuple[int, int]:
    """문장이 있는 ready 사진(추천 pending)과 그 rank_photo 작업. (작업 id, 사진 id)."""
    image_id = insert_photo(conn, status="ready")
    conn.execute("UPDATE page_images SET rank_status = 'pending' WHERE id = %s", (image_id,))
    insert_page_sentences(conn, image_id, texts)
    return insert_rank_job(conn, image_id), image_id


def requeue(conn: psycopg.Connection, job_id: int, *, attempts: int | None = None) -> None:
    conn.execute(
        """
        UPDATE processing_jobs
        SET status = 'queued', attempts = coalesce(%s, attempts), run_after = now() - interval '1 second'
        WHERE id = %s
        """,
        (attempts, job_id),
    )


@pytest.mark.display(
    "LATE-REC V1 분석 작업 → 문장·표시만 저장해 사진 ready, 추천 상태 none, 추천 작업 없음, LLM 안 부름"
)
def test_analyze_does_not_rank(db, seaweedfs, make_worker):
    image_id = stored_photo(db, seaweedfs)
    job_id = insert_analyze_job(db, image_id)
    llm = FakeLlm([1, 0])

    assert make_worker(llm, "TwoSentencesAnalyzer").process_one() is True

    assert job_row(db, job_id)["status"] == "done"
    photo = photo_row(db, image_id)
    assert (photo["status"], photo["rank_status"]) == ("ready", "none")
    rows = page_sentence_rows(db, image_id)
    assert [r["raw_text"] for r in rows] == ["새 문장 하나", "새 문장 둘"]
    assert all(r["llm_rank"] is None for r in rows)
    assert rank_jobs(db, image_id) == []
    assert llm.calls == []

    # 대조: 누른 뒤(서버가 pending과 작업을 넣음) 다음 작업이 순위를 채운다
    db.execute("UPDATE page_images SET rank_status = 'pending' WHERE id = %s", (image_id,))
    insert_rank_job(db, image_id)
    assert make_worker(llm).process_one() is True
    assert llm.calls == [["새 문장 하나", "새 문장 둘"]]
    assert [r["llm_rank"] for r in page_sentence_rows(db, image_id)] == [2, 1]
    assert photo_row(db, image_id)["rank_status"] == "done"


@pytest.mark.display("LATE-REC V2 추천 작업 → 문장 글을 idx 순으로 보내 순위를 채우고 추천 상태 done")
def test_rank_job_fills_ranks(db, make_worker):
    job_id, image_id = ready_photo_waiting_rank(db, ["가.", "나.", "다."])
    llm = FakeLlm([2, 0])

    assert make_worker(llm).process_one() is True

    assert llm.calls == [["가.", "나.", "다."]]
    assert job_row(db, job_id)["status"] == "done"
    photo = photo_row(db, image_id)
    assert (photo["status"], photo["rank_status"]) == ("ready", "done")
    rows = page_sentence_rows(db, image_id)
    assert [r["llm_rank"] for r in rows] == [2, None, 1]
    assert [r["llm_prompt_version"] for r in rows] == [RANK_PROMPT_VERSION, None, RANK_PROMPT_VERSION]


@pytest.mark.display("LATE-REC V3 같은 추천 작업을 다시 함 → 새 순위만 남는다")
def test_rank_job_is_idempotent(db, make_worker):
    job_id, image_id = ready_photo_waiting_rank(db, ["가.", "나.", "다."])
    assert make_worker(FakeLlm([0, 1])).process_one() is True
    requeue(db, job_id)

    assert make_worker(FakeLlm([2])).process_one() is True

    assert [r["llm_rank"] for r in page_sentence_rows(db, image_id)] == [None, None, 1]
    assert photo_row(db, image_id)["rank_status"] == "done"


@pytest.mark.display("LATE-REC V4 LLM 실패 → 횟수가 남으면 다시 대기, 마지막이면 추천 없이 done")
def test_rank_failure_retries_then_finishes_without_ranks(db, make_worker, make_settings):
    max_attempts = make_settings().max_attempts
    job_id, image_id = ready_photo_waiting_rank(db, ["가.", "나."])

    assert make_worker(FakeLlm(fail="llm_error")).process_one() is True

    job = job_row(db, job_id)
    assert (job["status"], job["last_error"]) == ("queued", "llm_error")
    photo = photo_row(db, image_id)
    assert (photo["status"], photo["rank_status"]) == ("ready", "pending")

    requeue(db, job_id, attempts=max_attempts - 1)
    assert make_worker(FakeLlm(fail="llm_error")).process_one() is True

    job = job_row(db, job_id)
    assert (job["status"], job["attempts"]) == ("failed", max_attempts)
    photo = photo_row(db, image_id)
    assert (photo["status"], photo["rank_status"]) == ("ready", "done")
    rows = page_sentence_rows(db, image_id)
    assert [r["raw_text"] for r in rows] == ["가.", "나."]
    assert all(r["llm_rank"] is None for r in rows)


@pytest.mark.display("LATE-REC V5 키나 문장이 없음 → LLM을 부르지 않고 추천 없이 done")
def test_rank_without_key_or_sentences(db, make_worker):
    job_id, image_id = ready_photo_waiting_rank(db, ["가."])
    keyless = FakeLlm([0], available=False)

    assert make_worker(keyless).process_one() is True

    assert keyless.calls == []
    assert job_row(db, job_id)["status"] == "done"
    assert photo_row(db, image_id)["rank_status"] == "done"
    assert page_sentence_rows(db, image_id)[0]["llm_rank"] is None

    empty_job, empty_image = ready_photo_waiting_rank(db, [])
    llm = FakeLlm([0])
    assert make_worker(llm).process_one() is True
    assert llm.calls == []
    assert job_row(db, empty_job)["status"] == "done"
    assert photo_row(db, empty_image)["rank_status"] == "done"


@pytest.mark.display("LATE-REC V6 다른 워커가 추천 작업을 다시 가져감 → 늦은 순위 쓰기는 0행, 지금 시도는 쓴다")
def test_stale_rank_attempt_writes_nothing(db, db_conninfo, make_settings):
    job_id, image_id = ready_photo_waiting_rank(db, ["가.", "나."])
    first = JobQueue(db_conninfo, make_settings())
    second = JobQueue(db_conninfo, make_settings())
    try:
        mine = first.claim()
        assert mine is not None and mine.job_type == "rank_photo" and mine.texts == ("가.", "나.")
        set_job_times(db, job_id, locked_until="-1 second")
        theirs = second.claim()
        assert theirs is not None and theirs.id == job_id and theirs.attempts == 2

        assert first.complete_rank(mine, [1], RANK_PROMPT_VERSION) is False
        assert job_row(db, job_id)["status"] == "processing"
        assert photo_row(db, image_id)["rank_status"] == "pending"
        assert all(r["llm_rank"] is None for r in page_sentence_rows(db, image_id))

        assert second.complete_rank(theirs, [1], RANK_PROMPT_VERSION) is True
        assert [r["llm_rank"] for r in page_sentence_rows(db, image_id)] == [None, 1]
        assert photo_row(db, image_id)["rank_status"] == "done"
    finally:
        first.close()
        second.close()


@pytest.mark.display("LATE-REC V7 임대가 끝나고 횟수를 다 쓴 추천 작업 → 사진은 그대로, 추천 상태만 done")
def test_exhausted_rank_lease_finishes_rank_status(db, db_conninfo, make_settings):
    settings = make_settings()
    job_id, image_id = ready_photo_waiting_rank(db, ["가."])
    db.execute(
        "UPDATE processing_jobs SET status = 'processing', attempts = %s WHERE id = %s",
        (settings.max_attempts, job_id),
    )
    set_job_times(db, job_id, locked_until="-1 second")
    queue = JobQueue(db_conninfo, settings)
    try:
        assert queue.claim() is None
    finally:
        queue.close()

    assert job_row(db, job_id)["status"] == "failed"
    photo = photo_row(db, image_id)
    assert (photo["status"], photo["rank_status"]) == ("ready", "done")


@pytest.mark.display("LATE-REC V8 키가 있는 분석기 → 순위를 고르지 않고 LLM을 부르지 않는다")
def test_analyzer_does_not_rank(monkeypatch):
    image, client_ocr = book_page_with_ocr()
    monkeypatch.setenv("ANTHROPIC_API_KEY", "fake-anthropic-key")
    analyzer = OcrOnlyAnalyzer()
    llm = FakeLlm([0])
    analyzer.llm = llm

    result = analyzer.analyze(image, client_ocr)

    assert is_valid(result)
    assert result.sentences
    assert all(s.llm_rank is None for s in result.sentences)
    assert llm.calls == []

    # 비교 도구(`compare.py`)는 바로 붙인다
    ranked = with_ranks(result, analyzer.rank([s.raw_text for s in result.sentences]))
    assert llm.calls == [[s.raw_text for s in result.sentences]]
    assert [s.llm_rank for s in ranked.sentences[:1]] == [1]
    assert is_valid(ranked)
