"""남긴 문장의 임베딩(WRK-06). 실제 PostgreSQL과 가짜 Voyage 서버(`support.voyage`)로 확인한다.

- 처리는 `Worker.process_one()` 경로다. "다른 워커"는 같은 DB에 연결한 두 번째 `JobQueue`다.
- 워커가 Voyage를 기다리는 사이의 일(문장 고치기·지우기, 새 작업 넣기)은 가짜 서버의 고리로 끼운다.
- 시각은 DB `now()` 기준 ±2초. 시계를 움직이지 않는다.
- 예외·경합 주입은 구현을 고치지 않고 DB 트리거로 만든다.
"""

from __future__ import annotations

import json
import logging
import time
from collections.abc import Callable, Iterator, Mapping

import psycopg
import pytest
from support.db import (
    delete_highlight,
    edit_highlight,
    embed_job_rows,
    highlight_row,
    insert_embed_job,
    insert_highlight,
    job_row,
    restart_ids,
    seconds_from_now,
    set_job_times,
)
from support.voyage import DIMENSIONS, FakeVoyage, embedding_reply, json_reply, text_reply, vector

from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

TOLERANCE = 2
MODEL = "voyage-3.5-lite"
API_KEY = "voyage-key-SECRET-42"


@pytest.fixture
def fake_voyage() -> Iterator[FakeVoyage]:
    fake = FakeVoyage()
    yield fake
    fake.close()


@pytest.fixture
def make_queue(db_conninfo: str, make_settings: Callable[..., object]) -> Iterator[Callable[..., JobQueue]]:
    """`JobQueue`. 부를 때마다 새 큐(다른 워커)다."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str] | None = None) -> JobQueue:
        queue = JobQueue(db_conninfo, make_settings(overrides))
        queues.append(queue)
        return queue

    yield build
    for queue in queues:
        queue.close()


@pytest.fixture
def make_worker(
    db_conninfo: str, make_settings: Callable[..., object], fake_voyage: FakeVoyage
) -> Iterator[Callable[..., Worker]]:
    """가짜 Voyage를 보는 `Worker(settings, queue)`. 키는 `API_KEY`, 모델은 기본값."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str] | None = None) -> Worker:
        settings = make_settings(
            {"WORKER_EMBED_ENDPOINT": fake_voyage.url, "VOYAGE_API_KEY": API_KEY, **(overrides or {})}
        )
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def assert_embedding(actual: list[float] | None, expected: list[float]) -> None:
    assert actual is not None
    assert len(actual) == DIMENSIONS
    assert actual == pytest.approx(expected, abs=1e-6)


def queued_embed_job(db, **highlight) -> tuple[int, int]:
    """문장과 그 `queued` 임베딩 작업. (작업 id, 문장 id)."""
    highlight_id = insert_highlight(db, **highlight)
    return insert_embed_job(db, highlight_id), highlight_id


@pytest.mark.display("WRK-06 V36 보이는 글만 보내고 받은 벡터를 씀")
def test_embeds_visible_text(db, make_worker, fake_voyage):
    values = vector(36)
    fake_voyage.reply = embedding_reply(values)
    job_id, highlight_id = queued_embed_job(db, text="가나다", text_version=1)
    worker = make_worker()

    assert worker.process_one() is True

    assert len(fake_voyage.received) == 1
    request = fake_voyage.received[0]
    assert request.json() == {"input": ["가나다"], "model": MODEL}
    assert request.headers["authorization"] == f"Bearer {API_KEY}"

    highlight = highlight_row(db, highlight_id)
    assert_embedding(highlight["embedding"], values)
    assert highlight["embedding_model"] == MODEL
    assert highlight["embedded_text_version"] == 1
    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["locked_until"] is None


@pytest.mark.display("WRK-06 V37 고친 글이 있으면 고친 글을 보냄")
def test_sends_edited_text(db, make_worker, fake_voyage):
    worker = make_worker()
    job_id, highlight_id = queued_embed_job(db, text="원래 글", edited_text="고친 글")

    assert worker.process_one() is True

    assert fake_voyage.received[-1].json()["input"] == ["고친 글"]
    assert job_row(db, job_id)["status"] == "done"

    # 대조(V36): 고친 글이 없으면 원래 글
    plain_job, _ = queued_embed_job(db, text="가나다")
    assert worker.process_one() is True

    assert fake_voyage.received[-1].json()["input"] == ["가나다"]
    assert job_row(db, plain_job)["status"] == "done"


@pytest.mark.display("WRK-06 V38 응답 전에 문장을 고치면 쓰지 않고 새 작업이 맡음")
def test_edit_during_call_leaves_embedding_to_new_job(db, make_worker, fake_voyage):
    job_id, highlight_id = queued_embed_job(db, text="원래 글", text_version=1)
    new_jobs: list[int] = []

    def edit_and_enqueue(_request) -> None:
        edit_highlight(db, highlight_id, "고친 글")
        new_jobs.append(insert_embed_job(db, highlight_id))

    fake_voyage.on_next_request(edit_and_enqueue)
    fake_voyage.reply = embedding_reply(vector(1))
    worker = make_worker()

    assert worker.process_one() is True

    assert fake_voyage.hook_errors == []
    assert fake_voyage.received[0].json()["input"] == ["원래 글"]
    highlight = highlight_row(db, highlight_id)
    assert highlight["text_version"] == 2
    assert highlight["embedding"] is None
    assert highlight["embedded_text_version"] is None
    assert job_row(db, job_id)["status"] == "done"
    assert len(new_jobs) == 1
    assert job_row(db, new_jobs[0])["status"] == "queued"

    # 이어서 새 작업을 처리한다
    fake_voyage.reply = embedding_reply(vector(2))
    assert worker.process_one() is True

    assert len(fake_voyage.received) == 2
    assert fake_voyage.received[1].json()["input"] == ["고친 글"]
    highlight = highlight_row(db, highlight_id)
    assert_embedding(highlight["embedding"], vector(2))
    assert highlight["embedded_text_version"] == 2
    assert job_row(db, new_jobs[0])["status"] == "done"

    # 대조(V36): 고치지 않으면 그 응답을 쓴다
    fake_voyage.reply = embedding_reply(vector(3))
    plain_job, plain_highlight = queued_embed_job(db, text="가나다")
    assert worker.process_one() is True

    highlight = highlight_row(db, plain_highlight)
    assert_embedding(highlight["embedding"], vector(3))
    assert highlight["embedded_text_version"] == 1
    assert job_row(db, plain_job)["status"] == "done"


@pytest.mark.display("WRK-06 V39 지운 문장은 부르지 않고 done, 처리 중 지우면 쓰지 않음")
def test_deleted_highlight_is_not_embedded(db, make_worker, fake_voyage):
    worker = make_worker()

    # 가져가기 전에 지워짐: Voyage를 부르지 않는다
    job_id, highlight_id = queued_embed_job(db, text="지운 문장", deleted=True)
    assert worker.process_one() is True

    assert len(fake_voyage.received) == 0
    assert job_row(db, job_id)["status"] == "done"
    assert highlight_row(db, highlight_id)["embedding"] is None

    # 처리 중에 지워짐: 부르지만 쓰지 않는다
    during_job, during_highlight = queued_embed_job(db, text="처리 중 지운 문장")
    fake_voyage.on_next_request(lambda _request: delete_highlight(db, during_highlight))
    assert worker.process_one() is True

    assert fake_voyage.hook_errors == []
    assert len(fake_voyage.received) == 1
    assert highlight_row(db, during_highlight)["deleted_at"] is not None
    assert highlight_row(db, during_highlight)["embedding"] is None
    assert job_row(db, during_job)["status"] == "done"


@pytest.mark.display("WRK-06 V40 Voyage 오류·모양이 다르면 embedding_error로 다시")
def test_bad_voyage_responses_are_embedding_error(db, make_worker, fake_voyage):
    worker = make_worker()
    cases = {
        "500": json_reply({"detail": "server error"}, status=500),
        "401": json_reply({"detail": "invalid key"}, status=401),
        "512개 벡터": embedding_reply(vector(40, size=512)),
        "data 빈 목록": json_reply({"object": "list", "data": [], "model": MODEL}),
        "JSON 아님": text_reply("not json"),
    }
    for name, reply in cases.items():
        fake_voyage.reply = reply
        job_id, highlight_id = queued_embed_job(db)

        assert worker.process_one() is True

        job = job_row(db, job_id)
        assert (name, job["status"]) == (name, "queued")
        assert (name, job["last_error"]) == (name, "embedding_error")
        assert (name, abs(seconds_from_now(db, job["run_after"]) - 30) <= TOLERANCE) == (name, True)
        assert (name, highlight_row(db, highlight_id)["embedding"]) == (name, None)

    # attempts 2·3에서 실패하면 2분·10분 뒤
    fake_voyage.reply = json_reply({"detail": "server error"}, status=500)
    for previous_attempts, delay in ((1, 120), (2, 600)):
        highlight_id = insert_highlight(db)
        job_id = insert_embed_job(
            db,
            highlight_id,
            status="processing",
            attempts=previous_attempts,
            run_after="-2 minutes",
            locked_until="-1 second",
        )

        assert worker.process_one() is True

        job = job_row(db, job_id)
        assert job["attempts"] == previous_attempts + 1
        assert job["status"] == "queued"
        assert job["last_error"] == "embedding_error"
        assert abs(seconds_from_now(db, job["run_after"]) - delay) <= TOLERANCE

    # 대조(V36): 200·1024개면 쓴다
    fake_voyage.reply = embedding_reply(vector(41))
    job_id, highlight_id = queued_embed_job(db)
    assert worker.process_one() is True

    assert job_row(db, job_id)["status"] == "done"
    assert_embedding(highlight_row(db, highlight_id)["embedding"], vector(41))


@pytest.mark.display("WRK-06 V41 제한 시간 1초에 3초 늦으면 embedding_timeout")
def test_slow_voyage_times_out(db, make_worker, fake_voyage):
    fake_voyage.reply = embedding_reply(vector(0), delay=3)
    worker = make_worker({"WORKER_EMBED_TIMEOUT_SECONDS": "1"})
    job_id, highlight_id = queued_embed_job(db)

    started = time.monotonic()
    assert worker.process_one() is True
    elapsed = time.monotonic() - started

    assert elapsed <= 2
    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "embedding_timeout"
    assert highlight_row(db, highlight_id)["embedding"] is None


@pytest.mark.display("WRK-06 V42 기다리는 작업이 있으면 재시도 대신 done")
def test_failure_with_waiting_job_finishes_as_done(db, make_worker, fake_voyage):
    job_a, highlight_id = queued_embed_job(db)
    waiting: list[int] = []
    fake_voyage.on_next_request(lambda _request: waiting.append(insert_embed_job(db, highlight_id)))
    fake_voyage.reply = json_reply({"detail": "server error"}, status=500)
    worker = make_worker()

    assert worker.process_one() is True

    assert fake_voyage.hook_errors == []
    assert len(waiting) == 1
    job_b = waiting[0]
    a = job_row(db, job_a)
    assert a["status"] == "done"
    assert a["locked_until"] is None
    b = job_row(db, job_b)
    assert b["status"] == "queued"
    assert b["attempts"] == 0

    # 다음 가져가기가 B를 처리한다
    fake_voyage.reply = embedding_reply(vector(42))
    assert worker.process_one() is True

    assert job_row(db, job_b)["status"] == "done"
    assert_embedding(highlight_row(db, highlight_id)["embedding"], vector(42))

    # 대조(V40): 기다리는 작업이 없으면 A는 queued로 다시
    fake_voyage.reply = json_reply({"detail": "server error"}, status=500)
    alone_job, _ = queued_embed_job(db)
    assert worker.process_one() is True

    alone = job_row(db, alone_job)
    assert alone["status"] == "queued"
    assert alone["last_error"] == "embedding_error"


@pytest.mark.display("WRK-06 V49 재시도 UPDATE에서 유니크 위반이 나도 done")
def test_unique_violation_on_retry_finishes_as_done(db, make_worker, fake_voyage):
    job_a, highlight_id = queued_embed_job(db)
    fake_voyage.reply = json_reply({"detail": "server error"}, status=500)
    worker = make_worker()

    # A가 processing → queued로 바뀌는 UPDATE의 행 쓰기 직전(조건 검사 뒤)에, 다른 트랜잭션(dblink)이
    # 같은 문장의 queued 작업 B를 넣고 커밋한다. 그래서 A의 UPDATE가 ux_processing_jobs_embed_queued에 걸린다(23505)
    db.execute("CREATE EXTENSION IF NOT EXISTS dblink")
    db.execute(
        f"""
        CREATE FUNCTION test_v49_insert_waiting() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            IF OLD.id = {int(job_a)} AND OLD.status = 'processing' AND NEW.status = 'queued'
               AND NOT EXISTS (SELECT 1 FROM processing_jobs
                               WHERE job_type = 'embed_highlight' AND highlight_id = {int(highlight_id)}
                                 AND status = 'queued') THEN
                PERFORM dblink_exec(
                    'dbname=' || current_database() || ' user=' || current_user,
                    'INSERT INTO processing_jobs (job_type, highlight_id, status, attempts, run_after,
                                                  created_at, updated_at)
                     VALUES (''embed_highlight'', {int(highlight_id)}, ''queued'', 0, now(), now(), now())');
            END IF;
            RETURN NEW;
        END $$
        """
    )
    db.execute(
        "CREATE TRIGGER test_v49_insert_waiting BEFORE UPDATE ON processing_jobs "
        "FOR EACH ROW EXECUTE FUNCTION test_v49_insert_waiting()"
    )
    try:
        assert worker.process_one() is True
    finally:
        db.execute("DROP TRIGGER IF EXISTS test_v49_insert_waiting ON processing_jobs")
        db.execute("DROP FUNCTION IF EXISTS test_v49_insert_waiting()")
        db.execute("DROP EXTENSION IF EXISTS dblink")

    jobs = embed_job_rows(db, highlight_id)
    assert [job["id"] for job in jobs][0] == job_a
    assert len(jobs) == 2
    a, b = jobs
    assert a["status"] == "done"
    assert a["locked_until"] is None
    assert b["status"] == "queued"
    assert b["attempts"] == 0


@pytest.mark.display("WRK-06 V44 attempts 4의 임베딩 실패는 failed, 기다리는 작업 그대로")
def test_last_attempt_embed_failure_fails_and_keeps_waiting_job(db, make_worker, fake_voyage):
    highlight_id = insert_highlight(db)
    job_a = insert_embed_job(
        db, highlight_id, status="processing", attempts=3, run_after="-5 minutes", locked_until="-1 second"
    )
    job_b = insert_embed_job(db, highlight_id, run_after="1 minute")
    b_before = job_row(db, job_b)
    fake_voyage.reply = json_reply({"detail": "server error"}, status=500)
    worker = make_worker()

    assert worker.process_one() is True

    a = job_row(db, job_a)
    assert a["attempts"] == 4
    assert a["status"] == "failed"
    assert a["last_error"] == "embedding_error"
    assert job_row(db, job_b) == b_before
    assert b_before["status"] == "queued"


@pytest.mark.display("WRK-06 V46 다른 워커가 다시 가져가면 완료·실패 쓰기 0행")
def test_stale_attempt_embed_writes_nothing(db, make_queue):
    job_id, highlight_id = queued_embed_job(db, text="가나다")
    first = make_queue()
    second = make_queue()

    mine = first.claim()
    assert mine is not None and mine.id == job_id and mine.attempts == 1
    set_job_times(db, job_id, locked_until="-1 second")
    theirs = second.claim()
    assert theirs is not None and theirs.id == job_id and theirs.attempts == 2

    assert first.complete_embed(mine, vector(46)) is False
    assert first.fail(mine, "embedding_error") is False

    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 2
    assert job["last_error"] is None
    highlight = highlight_row(db, highlight_id)
    assert highlight["embedding"] is None
    assert highlight["embedded_text_version"] is None

    # 대조(V36): 지금 시도 번호의 워커는 쓴다
    assert second.complete_embed(theirs, vector(46)) is True

    assert job_row(db, job_id)["status"] == "done"
    highlight = highlight_row(db, highlight_id)
    assert_embedding(highlight["embedding"], vector(46))
    assert highlight["embedding_model"] == MODEL
    assert highlight["embedded_text_version"] == 1


@pytest.mark.display("WRK-06 V47 highlights 쓰기 예외면 작업도 되돌림")
def test_highlight_write_failure_rolls_back_job(db, make_queue):
    job_id, highlight_id = queued_embed_job(db)
    queue = make_queue()
    claimed = queue.claim()
    assert claimed is not None and claimed.id == job_id

    db.execute(
        """
        CREATE FUNCTION test_v47_fail_highlight_update() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'test_v47 injected';
        END $$
        """
    )
    db.execute(
        "CREATE TRIGGER test_v47_fail_highlight_update BEFORE UPDATE ON highlights "
        "FOR EACH ROW EXECUTE FUNCTION test_v47_fail_highlight_update()"
    )
    try:
        with pytest.raises(psycopg.Error):
            queue.complete_embed(claimed, vector(47))
    finally:
        db.execute("DROP TRIGGER IF EXISTS test_v47_fail_highlight_update ON highlights")
        db.execute("DROP FUNCTION IF EXISTS test_v47_fail_highlight_update()")

    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 1
    assert highlight_row(db, highlight_id)["embedding"] is None

    # 대조(V36): 주입이 없으면 쓴다
    assert make_queue().complete_embed(claimed, vector(47)) is True

    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["locked_until"] is None
    highlight = highlight_row(db, highlight_id)
    assert_embedding(highlight["embedding"], vector(47))
    assert highlight["embedding_model"] == MODEL
    assert highlight["embedded_text_version"] == 1


@pytest.mark.display("WRK-06 V48 처리 중 작업 행이 지워지면 쓰기 없이 다음으로")
def test_deleted_embed_job_writes_nothing_and_moves_on(db, make_worker, fake_voyage):
    job_id, highlight_id = queued_embed_job(db)
    fake_voyage.on_next_request(lambda _request: db.execute("DELETE FROM processing_jobs WHERE id = %s", (job_id,)))
    fake_voyage.reply = embedding_reply(vector(48))
    worker = make_worker()

    assert worker.process_one() is True

    assert fake_voyage.hook_errors == []
    assert embed_job_rows(db, highlight_id) == []
    highlight = highlight_row(db, highlight_id)
    assert highlight["embedding"] is None
    assert highlight["embedded_text_version"] is None

    # 대조(V36): 다음 작업은 처리한다
    next_job, next_highlight = queued_embed_job(db)
    assert worker.process_one() is True

    assert job_row(db, next_job)["status"] == "done"
    assert_embedding(highlight_row(db, next_highlight)["embedding"], vector(48))


@pytest.mark.display("WRK-06 V45 문장 글과 키는 로그·last_error에 없음")
def test_embed_logs_hold_no_text_or_key(db, make_worker, fake_voyage, caplog):
    caplog.set_level(logging.DEBUG, logger="chaekmeokja_worker")
    secret_text = "SECRET-SENTENCE-9"
    restart_ids(db, "highlights", 6101)
    restart_ids(db, "processing_jobs", 5301)
    job_id, highlight_id = queued_embed_job(db, text=secret_text)
    assert (job_id, highlight_id) == (5301, 6101)
    fake_voyage.reply = json_reply({"detail": f"bad input: {secret_text}"}, status=500)
    worker = make_worker()

    assert worker.process_one() is True

    assert fake_voyage.received[0].json()["input"] == [secret_text]
    last_error = job_row(db, job_id)["last_error"]
    assert last_error == "embedding_error"
    assert secret_text not in last_error
    assert API_KEY not in last_error
    text = caplog.text
    assert secret_text not in text
    assert API_KEY not in text
    assert json.dumps(secret_text) not in text
    messages = [record.getMessage() for record in caplog.records]
    assert any("5301" in message and "6101" in message for message in messages)
