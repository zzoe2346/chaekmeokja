"""Voyage 키 없이 워커 실행(WRK-11). 키가 없으면 임베딩을 끄고, 임베딩 작업은 가져가지 않고 남긴다.

- V1·V2·V7은 실제 자식 프로세스(`python -m chaekmeokja_worker`)로 종료 코드와 stderr를 본다.
- V3~V6·V8은 같은 DB에 연결한 `JobQueue`·`Worker`로 본다. 가짜 Voyage(`support.voyage`)의 호출을 센다.
- "임베딩 꺼짐"은 `VOYAGE_API_KEY`를 뺀 설정, "켜짐"은 키를 넣은 설정이다.
- 시각은 DB `now()` 기준. 시계를 움직이지 않는다.
"""

from __future__ import annotations

import itertools
import signal
import time
from collections.abc import Callable, Iterator, Mapping
from pathlib import Path

import pytest
from support.db import (
    all_rows,
    highlight_row,
    insert_analyze_job,
    insert_embed_job,
    insert_highlight,
    insert_photo,
    job_row,
)
from support.process import RunningWorker, child_env, run_worker, start_worker
from support.storage import put_photo, s3_env
from support.voyage import DIMENSIONS, FakeVoyage, embedding_reply, vector

from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

CONFIG_ERROR = 2
DISABLED_WARNING = "embedding disabled reason=no_key"
API_KEY = "voyage-key-WRK11-5150"
# 출력에 나오면 안 되는 비밀 값(V7). 기본 값과 겹치지 않게 눈에 띄는 값으로 덮는다
S3_SECRET = "S3-SECRET-VALUE-WRK11-8812"
# 살아 있는지 보는 시간(V1 "2초 안에 끝나지 않음")
ALIVE_SECONDS = 2

_keys = itertools.count(1)


@pytest.fixture
def spawn(tmp_path: Path) -> Iterator[Callable[[Mapping[str, str]], RunningWorker]]:
    """워커 자식 프로세스를 띄운다. 테스트가 끝나면 남은 것을 죽인다."""
    running: list[RunningWorker] = []

    def build(env: Mapping[str, str]) -> RunningWorker:
        worker = start_worker(env, tmp_path / f"worker-{len(running) + 1}")
        running.append(worker)
        return worker

    yield build
    for worker in running:
        worker.stop()


@pytest.fixture
def fake_voyage() -> Iterator[FakeVoyage]:
    fake = FakeVoyage()
    yield fake
    fake.close()


@pytest.fixture
def make_queue(db_conninfo: str, make_settings: Callable[..., object]) -> Iterator[Callable[..., JobQueue]]:
    """`JobQueue(접속, 설정)`. 부를 때마다 새 큐(다른 워커)다. `overrides`는 설정 환경 변수."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str | None] | None = None) -> JobQueue:
        queue = JobQueue(db_conninfo, make_settings(overrides))
        queues.append(queue)
        return queue

    yield build
    for queue in queues:
        queue.close()


@pytest.fixture
def make_worker(
    db_conninfo: str, make_settings: Callable[..., object], fake_voyage: FakeVoyage, seaweedfs
) -> Iterator[Callable[..., Worker]]:
    """가짜 Voyage와 실제 저장소를 보는 `Worker(settings, queue)`. `overrides`로 키를 넣거나 뺀다."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str | None] | None = None) -> Worker:
        settings = make_settings(
            {
                **s3_env(seaweedfs),
                "WORKER_ANALYZER": "support.analyzers:ConfidentAnalyzer",
                "WORKER_EMBED_ENDPOINT": fake_voyage.url,
                **(overrides or {}),
            }
        )
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def disabled() -> dict[str, str | None]:
    """임베딩 꺼짐: 키를 뺀다."""
    return {"VOYAGE_API_KEY": None}


def enabled() -> dict[str, str | None]:
    """임베딩 켜짐: 키를 넣는다."""
    return {"VOYAGE_API_KEY": API_KEY}


def stored_photo_job(db, seaweedfs, *, run_after: str) -> int:
    """저장소에 바이트가 있는 `queued` 사진과 그 분석 작업. 작업 id."""
    key = f"photos/wrk11/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    image_id = insert_photo(db, status="queued", storage_key=key)
    return insert_analyze_job(db, image_id, run_after=run_after)


def stderr_of(worker: RunningWorker) -> str:
    return worker.stderr_path.read_text(encoding="utf-8", errors="replace")


def assert_starts_with_warning(worker: RunningWorker) -> str:
    """2초 동안 살아 있고, SIGTERM이면 0으로 끝나고, stderr에 경고 한 줄. 전체 출력을 돌려준다."""
    time.sleep(ALIVE_SECONDS)
    assert worker.process.poll() is None, worker.output()
    worker.process.send_signal(signal.SIGTERM)
    assert worker.process.wait(timeout=10) == 0
    assert DISABLED_WARNING in stderr_of(worker)
    return worker.output()


# --- 설정 ---


@pytest.mark.display("WRK-11 V1 VOYAGE_API_KEY 없음 → 설정 오류 없이 빈 키, 임베딩 꺼짐")
def test_settings_without_key_disable_embedding(make_settings):
    settings = make_settings(disabled())
    assert settings.voyage_api_key == ""
    assert settings.embedding_enabled is False

    # 대조: 키 있음 → 켜짐
    settings = make_settings(enabled())
    assert settings.voyage_api_key == API_KEY
    assert settings.embedding_enabled is True


@pytest.mark.display("WRK-11 V2 VOYAGE_API_KEY 빈 글·공백만 → 빈 키, 임베딩 꺼짐")
def test_settings_with_blank_key_disable_embedding(make_settings):
    for blank in ("", "   "):
        settings = make_settings({"VOYAGE_API_KEY": blank})
        assert settings.voyage_api_key == "", repr(blank)
        assert settings.embedding_enabled is False, repr(blank)

    # 대조: 키 있음 → 켜짐
    assert make_settings(enabled()).embedding_enabled is True


# --- 프로세스 ---


@pytest.mark.display("WRK-11 V1 VOYAGE_API_KEY 없음 → 워커가 시작하고 stderr에 embedding disabled 경고")
def test_worker_starts_without_key(db, make_env, spawn):
    worker = spawn(child_env(make_env(disabled())))
    assert_starts_with_warning(worker)

    # 대조: S3_ACCESS_KEY 없음 → 종료 코드 2 (S3 키는 그대로 필수)
    result = run_worker(child_env(make_env({**disabled(), "S3_ACCESS_KEY": None})))
    assert result.returncode == CONFIG_ERROR
    assert "S3_ACCESS_KEY" in result.stderr


@pytest.mark.display("WRK-11 V2 VOYAGE_API_KEY 빈 글·공백만 → V1과 같음, 키 있으면 경고 없음")
def test_worker_starts_with_blank_key(db, make_env, spawn):
    for blank in ("", "   "):
        worker = spawn(child_env(make_env({"VOYAGE_API_KEY": blank})))
        assert_starts_with_warning(worker)

    # 대조: 키 있음 → 시작하고 경고 없음
    worker = spawn(child_env(make_env(enabled())))
    time.sleep(ALIVE_SECONDS)
    assert worker.process.poll() is None, worker.output()
    worker.process.send_signal(signal.SIGTERM)
    assert worker.process.wait(timeout=10) == 0
    assert "embedding disabled" not in stderr_of(worker)


@pytest.mark.display("WRK-11 V7 임베딩 꺼짐 → 출력·로그에 S3_SECRET_KEY 값 없음")
def test_disabled_worker_does_not_print_secrets(db, make_env, spawn):
    worker = spawn(child_env(make_env({**disabled(), "S3_SECRET_KEY": S3_SECRET})))
    output = assert_starts_with_warning(worker)
    assert S3_SECRET not in output


# --- 가져가기 ---


@pytest.mark.display("WRK-11 V3 임베딩 꺼짐 → analyze_photo만 처리, embed_highlight는 queued·attempts 0·Voyage 호출 0")
def test_disabled_worker_skips_embed_and_analyzes_photo(db, seaweedfs, make_worker, make_queue, fake_voyage):
    highlight_id = insert_highlight(db, text="남길 문장")
    # embed_highlight가 먼저 생김(더 이른 run_after), analyze_photo가 나중
    embed_job = insert_embed_job(db, highlight_id, run_after="-1 minute")
    analyze_job = stored_photo_job(db, seaweedfs, run_after="-10 seconds")
    worker = make_worker(disabled())

    assert worker.process_one() is True

    assert job_row(db, analyze_job)["status"] == "done"
    embed = job_row(db, embed_job)
    assert embed["status"] == "queued"
    assert embed["attempts"] == 0
    assert fake_voyage.received == []
    # 남은 것은 임베딩 작업뿐이라 더 가져갈 것이 없다
    assert worker.process_one() is False
    assert job_row(db, embed_job)["status"] == "queued"
    assert fake_voyage.received == []

    # 대조: 임베딩 켜짐, 같은 큐(남은 embed_highlight와 나중에 생긴 analyze_photo) → embed_highlight를 먼저
    stored_photo_job(db, seaweedfs, run_after="-10 seconds")
    claimed = make_queue(enabled()).claim()
    assert claimed is not None
    assert claimed.id == embed_job
    assert claimed.job_type == "embed_highlight"


@pytest.mark.display("WRK-11 V4 임베딩 꺼짐, embed_highlight만 → 가져갈 것 없음(False), 행 그대로")
def test_disabled_worker_leaves_only_embed_jobs(db, make_worker, fake_voyage):
    highlight_id = insert_highlight(db, text="남길 문장")
    insert_embed_job(db, highlight_id, run_after="-1 minute")
    jobs_before = all_rows(db, "processing_jobs")
    highlight_before = highlight_row(db, highlight_id)
    worker = make_worker(disabled())

    assert worker.process_one() is False

    assert all_rows(db, "processing_jobs") == jobs_before
    assert highlight_row(db, highlight_id) == highlight_before
    assert fake_voyage.received == []


@pytest.mark.display("WRK-11 V5 임베딩 꺼짐, 임대 끝난 embed_highlight attempts 4 → failed로 바뀌지 않음")
def test_disabled_queue_does_not_fail_exhausted_embed_job(db, make_queue):
    highlight_id = insert_highlight(db)
    embed_job = insert_embed_job(
        db, highlight_id, status="processing", attempts=4, run_after="-5 minutes", locked_until="-1 second"
    )
    jobs_before = all_rows(db, "processing_jobs")

    assert make_queue(disabled()).claim() is None

    assert all_rows(db, "processing_jobs") == jobs_before
    job = job_row(db, embed_job)
    assert job["status"] == "processing"
    assert job["attempts"] == 4
    assert job["last_error"] is None

    # 대조: 임베딩 켜짐 → failed
    assert make_queue(enabled()).claim() is None
    assert job_row(db, embed_job)["status"] == "failed"


@pytest.mark.display("WRK-11 V8 임베딩 꺼짐, 임대 끝난 embed_highlight attempts 1 → 가져가지 않고 그대로")
def test_disabled_queue_does_not_reclaim_expired_embed_job(db, make_queue):
    highlight_id = insert_highlight(db)
    embed_job = insert_embed_job(
        db, highlight_id, status="processing", attempts=1, run_after="-5 minutes", locked_until="-1 second"
    )

    assert make_queue(disabled()).claim() is None

    job = job_row(db, embed_job)
    assert job["status"] == "processing"
    assert job["attempts"] == 1

    # 대조: 임베딩 켜짐 → 가져가고 attempts 2
    claimed = make_queue(enabled()).claim()
    assert claimed is not None
    assert claimed.id == embed_job
    assert claimed.attempts == 2
    assert job_row(db, embed_job)["attempts"] == 2


@pytest.mark.display("WRK-11 V6 꺼진 채 남은 embed_highlight → 키를 넣은 새 워커가 처리해 embedding 저장")
def test_new_worker_with_key_embeds_left_jobs(db, make_worker, fake_voyage):
    highlight_id = insert_highlight(db, text="나중에 임베딩할 문장", text_version=1)
    embed_job = insert_embed_job(db, highlight_id, run_after="-1 minute")

    # 꺼진 워커는 남긴다
    assert make_worker(disabled()).process_one() is False
    assert job_row(db, embed_job)["status"] == "queued"
    assert job_row(db, embed_job)["attempts"] == 0
    assert highlight_row(db, highlight_id)["embedding"] is None

    # 키를 넣어 새 워커를 만든다
    values = vector(11)
    fake_voyage.reply = embedding_reply(values)
    assert make_worker(enabled()).process_one() is True

    assert len(fake_voyage.received) == 1
    assert fake_voyage.received[0].json()["input"] == ["나중에 임베딩할 문장"]
    assert fake_voyage.received[0].headers["authorization"] == f"Bearer {API_KEY}"
    highlight = highlight_row(db, highlight_id)
    assert highlight["embedding"] is not None
    assert len(highlight["embedding"]) == DIMENSIONS
    assert highlight["embedding"] == pytest.approx(values, abs=1e-6)
    assert highlight["embedded_text_version"] == 1
    assert job_row(db, embed_job)["status"] == "done"
