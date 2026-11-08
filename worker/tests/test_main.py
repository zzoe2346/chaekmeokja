"""워커 실행 반복, 시작 검사, 종료 신호, DB 재연결(WRK-05).

- V21·V32·V22·V23·V50은 실제 자식 프로세스(`python -m chaekmeokja_worker`, 작업 디렉터리 `worker/`)로
  종료 코드와 출력을 본다. 설정은 `make_env(...)`의 환경 변수로만 넘긴다.
- V24는 `chaekmeokja_worker.__main__.run(worker, settings, stop)`을 스레드에서 돌린다.
- 시각 기대(2초 안, 3초 안)는 테스트 쪽 `time.monotonic()`으로 잰다. 시계를 움직이지 않는다.
"""

from __future__ import annotations

import itertools
import signal
import threading
import time
from collections.abc import Callable, Iterator, Mapping
from pathlib import Path

import psycopg
import pytest
from support.analyzers import PID_PATH_ENV, RECORD_PATH_ENV, SLEEP_SECONDS_ENV
from support.db import insert_analyze_job, insert_photo, job_row, other_client_count
from support.process import RunningWorker, child_env, run_worker, start_worker, wait_until
from support.storage import put_photo, s3_env

from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

CONFIG_ERROR = 2
# 출력에 나오면 안 되는 비밀 값. 기본 값과 겹치지 않게 눈에 띄는 값으로 덮는다
S3_SECRET = "S3-SECRET-VALUE-7731"
VOYAGE_SECRET = "VOYAGE-KEY-VALUE-4419"
SECRETS = {"S3_SECRET_KEY": S3_SECRET, "VOYAGE_API_KEY": VOYAGE_SECRET}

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


def stored_photo_job(db, seaweedfs, *, run_after: str = "-1 second") -> int:
    """저장소에 바이트가 있는 `queued` 사진과 그 분석 작업. 작업 id."""
    key = f"photos/main/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    image_id = insert_photo(db, status="queued", storage_key=key)
    return insert_analyze_job(db, image_id, run_after=run_after)


def wait_for_worker_connected(db, worker: RunningWorker) -> None:
    """띄운 워커가 DB에 붙을 때까지(빈 큐를 보고 쉬기 시작할 때까지) 기다린다."""
    wait_until(lambda: worker.process.poll() is not None or other_client_count(db) > 0, timeout=15)


def wait_for_status(db, job_id: int, status: str, timeout: float) -> bool:
    return wait_until(lambda: job_row(db, job_id)["status"] == status, timeout=timeout)


def assert_no_secrets(output: str) -> None:
    assert S3_SECRET not in output
    assert VOYAGE_SECRET not in output


@pytest.mark.display("WRK-05 V21 설정이 틀리면 종료 코드 2")
def test_bad_config_exits_with_code_2(make_env):
    # S3_ACCESS_KEY 없음 → 종료 코드 2, 출력에 변수 이름
    result = run_worker(child_env(make_env({**SECRETS, "S3_ACCESS_KEY": None})))
    assert result.returncode == CONFIG_ERROR
    assert "S3_ACCESS_KEY" in result.stderr
    assert_no_secrets(result.stdout + result.stderr)

    # VOYAGE_API_KEY 없음 → 종료 코드 2
    result = run_worker(child_env(make_env({"S3_SECRET_KEY": S3_SECRET, "VOYAGE_API_KEY": None})))
    assert result.returncode == CONFIG_ERROR
    assert "VOYAGE_API_KEY" in result.stderr
    assert_no_secrets(result.stdout + result.stderr)

    # WORKER_MAX_ATTEMPTS 4에 간격 2개 → 종료 코드 2
    result = run_worker(
        child_env(make_env({**SECRETS, "WORKER_MAX_ATTEMPTS": "4", "WORKER_RETRY_DELAYS_SECONDS": "30,120"}))
    )
    assert result.returncode == CONFIG_ERROR
    assert_no_secrets(result.stdout + result.stderr)

    # WORKER_EMBED_TIMEOUT_SECONDS 60에 임대 60 → 종료 코드 2
    result = run_worker(
        child_env(make_env({**SECRETS, "WORKER_EMBED_TIMEOUT_SECONDS": "60", "WORKER_JOB_LEASE_SECONDS": "60"}))
    )
    assert result.returncode == CONFIG_ERROR
    assert_no_secrets(result.stdout + result.stderr)


@pytest.mark.display("WRK-05 V32 숫자가 아니면 종료 코드 2, 값은 출력하지 않음")
def test_non_numeric_config_exits_without_value(db, make_env, spawn):
    result = run_worker(child_env(make_env({**SECRETS, "WORKER_MAX_ATTEMPTS": "abc"})))
    assert result.returncode == CONFIG_ERROR
    assert "WORKER_MAX_ATTEMPTS" in result.stderr
    assert "abc" not in result.stdout + result.stderr
    assert_no_secrets(result.stdout + result.stderr)

    # 대조: 올바른 값 → 시작함(살아 있다가 SIGTERM에 0으로 끝남)
    worker = spawn(child_env(make_env({**SECRETS, "WORKER_MAX_ATTEMPTS": "4"})))
    time.sleep(2)
    assert worker.process.poll() is None, worker.output()
    worker.process.send_signal(signal.SIGTERM)
    assert worker.process.wait(timeout=10) == 0
    assert_no_secrets(worker.output())


@pytest.mark.display("WRK-05 V22 빈 큐에서 쉬다가 넣은 작업을 2초 안에 done")
def test_idle_worker_picks_up_new_job(db, seaweedfs, make_env, spawn, tmp_path):
    calls = tmp_path / "calls.txt"
    env = make_env(
        {
            **s3_env(seaweedfs),
            "WORKER_ANALYZER": "support.analyzers:CountingConfidentAnalyzer",
            "WORKER_IDLE_SLEEP_SECONDS": "0.2",
        }
    )
    worker = spawn(child_env(env, {RECORD_PATH_ENV: str(calls)}))
    wait_for_worker_connected(db, worker)

    time.sleep(0.5)
    assert worker.process.poll() is None, worker.output()
    # 큐가 빈 동안 분석기는 안 불림
    assert not calls.exists()

    job_id = stored_photo_job(db, seaweedfs)
    inserted = time.monotonic()
    wait_for_status(db, job_id, "done", timeout=5)
    elapsed = time.monotonic() - inserted
    assert job_row(db, job_id)["status"] == "done"
    assert elapsed <= 2


@pytest.mark.display("WRK-05 V23 분석 중 SIGTERM이면 그 작업은 끝내고 0으로 종료")
def test_sigterm_finishes_current_job(db, seaweedfs, make_env, spawn, tmp_path):
    pid_file = tmp_path / "pid.txt"
    first_job = stored_photo_job(db, seaweedfs, run_after="-2 seconds")
    second_job = stored_photo_job(db, seaweedfs, run_after="-1 second")
    env = make_env({**s3_env(seaweedfs), "WORKER_ANALYZER": "support.analyzers:SleepingAnalyzer"})
    worker = spawn(child_env(env, {SLEEP_SECONDS_ENV: "2", PID_PATH_ENV: str(pid_file)}))

    # 분석 자식이 pid를 남기면 2초 걸리는 분석 중이다
    wait_until(lambda: pid_file.exists() or worker.process.poll() is not None, timeout=20)
    assert pid_file.exists(), worker.output()
    worker.process.send_signal(signal.SIGTERM)

    assert worker.process.wait(timeout=15) == 0
    assert job_row(db, first_job)["status"] == "done"
    second = job_row(db, second_job)
    assert second["status"] == "queued"
    assert second["attempts"] == 0


@pytest.mark.display("WRK-05 V50 30초 쉬는 중 SIGTERM이면 3초 안에 0으로 종료")
def test_sigterm_wakes_idle_sleep(db, make_env, spawn):
    worker = spawn(child_env(make_env({"WORKER_IDLE_SLEEP_SECONDS": "30"})))
    wait_for_worker_connected(db, worker)
    time.sleep(0.5)
    assert worker.process.poll() is None, worker.output()

    signaled = time.monotonic()
    worker.process.send_signal(signal.SIGTERM)
    code = worker.process.wait(timeout=15)
    elapsed = time.monotonic() - signaled
    assert code == 0
    assert elapsed <= 3


@pytest.mark.display("WRK-05 V24 DB 연결이 한 번 실패해도 다음 반복에서 done")
def test_connection_failure_does_not_kill_loop(db, db_conninfo, seaweedfs, make_settings):
    from chaekmeokja_worker.__main__ import run

    job_id = stored_photo_job(db, seaweedfs)
    settings = make_settings(
        {
            **s3_env(seaweedfs),
            "WORKER_ANALYZER": "support.analyzers:ConfidentAnalyzer",
            "WORKER_IDLE_SLEEP_SECONDS": "0.2",
        }
    )
    calls = itertools.count(1)

    def connect_failing_once() -> psycopg.Connection:
        if next(calls) == 1:
            raise psycopg.OperationalError("시험: 첫 연결 실패")
        return psycopg.connect(db_conninfo, autocommit=True)

    queue = JobQueue(connect_failing_once, settings)
    worker = Worker(settings, queue)
    stop = threading.Event()
    errors: list[BaseException] = []

    def loop() -> None:
        try:
            run(worker, settings, stop)
        except BaseException as error:  # 반복이 죽었는지 본다
            errors.append(error)

    thread = threading.Thread(target=loop, daemon=True)
    thread.start()
    try:
        wait_for_status(db, job_id, "done", timeout=15)
        assert errors == []
        assert thread.is_alive()
        assert job_row(db, job_id)["status"] == "done"
        # 첫 연결은 실패했고, 다시 연결해 처리했다
        assert next(calls) >= 3
    finally:
        stop.set()
        thread.join(timeout=10)
        queue.close()
    assert not thread.is_alive()
    assert errors == []
