"""분석 실패 쓰기와 재시도(WRK-03), 사진 읽기 실패(WRK-04), 설정 값(WRK-05).

- "다른 워커"는 같은 DB에 연결한 두 번째 `JobQueue`다. 사진은 실제 SeaweedFS 컨테이너에 올린다.
- 시각은 DB `now()` 기준 ±2초. 시계를 움직이지 않고 "시간이 지난" 상황은 행 값을 고쳐 만든다.
- 시험용 분석기는 `support.analyzers`에 있고 동작 값을 환경 변수로 받는다(spawn 자식이 물려받는다).
"""

from __future__ import annotations

import itertools
import logging
import os
import time
from collections.abc import Callable, Iterator, Mapping

import psycopg
import pytest
from support.analyzers import (
    CRASH_ENV,
    PID_PATH_ENV,
    RECORD_PATH_ENV,
    SCENARIO_ENV,
    SECRET_MESSAGE,
    SLEEP_SECONDS_ENV,
)
from support.db import (
    insert_analyze_job,
    insert_photo,
    job_row,
    page_sentence_rows,
    photo_row,
    queued_photo_job,
    restart_ids,
    seconds_from_now,
    set_job_times,
)
from support.storage import put_photo, s3_env

from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

TOLERANCE = 2
_keys = itertools.count(1)


@pytest.fixture
def make_queue(db_conninfo: str, make_settings: Callable[..., object]) -> Iterator[Callable[..., JobQueue]]:
    """`JobQueue`. 부를 때마다 새 큐(다른 워커)다. `overrides`는 설정 환경 변수."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str] | None = None) -> JobQueue:
        queue = JobQueue(db_conninfo, make_settings(overrides))
        queues.append(queue)
        return queue

    yield build
    for queue in queues:
        queue.close()


@pytest.fixture
def make_worker(db_conninfo: str, make_settings: Callable[..., object], seaweedfs) -> Iterator[Callable[..., Worker]]:
    """실제 저장소를 보고 `support.analyzers`의 분석기를 쓰는 `Worker(settings, queue)`."""
    queues: list[JobQueue] = []

    def build(analyzer: str, overrides: Mapping[str, str] | None = None) -> Worker:
        settings = make_settings(
            {**s3_env(seaweedfs), "WORKER_ANALYZER": f"support.analyzers:{analyzer}", **(overrides or {})}
        )
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def stored_photo(db, seaweedfs, data: bytes = b"photo-bytes") -> int:
    """저장소에 바이트가 있는 `queued` 사진. 사진 id."""
    key = f"photos/failure/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, data)
    return insert_photo(db, status="queued", storage_key=key)


def stored_photo_job(db, seaweedfs, data: bytes = b"photo-bytes") -> tuple[int, int]:
    """저장소에 바이트가 있는 사진과 그 `queued` 분석 작업. (작업 id, 사진 id)."""
    image_id = stored_photo(db, seaweedfs, data)
    return insert_analyze_job(db, image_id), image_id


def stored_processing_job(db, seaweedfs, *, attempts: int) -> tuple[int, int]:
    """저장소에 바이트가 있고 임대가 끝난 `processing` 작업(다음 가져가기의 시도 번호는 attempts + 1)."""
    key = f"photos/failure/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    image_id = insert_photo(db, status="processing", storage_key=key)
    job_id = insert_analyze_job(
        db, image_id, status="processing", attempts=attempts, run_after="-2 minutes", locked_until="-1 second"
    )
    return job_id, image_id


def pid_is_gone(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return True
    return False


@pytest.mark.display("WRK-03 V10 분석기 예외면 30초·2분·10분 뒤 다시")
def test_analyzer_error_requeues_with_delays(db, seaweedfs, make_worker):
    job_id, image_id = stored_photo_job(db, seaweedfs)
    worker = make_worker("FailingAnalyzer")

    for attempts, delay in ((1, 30), (2, 120), (3, 600)):
        assert worker.process_one() is True

        job = job_row(db, job_id)
        assert job["attempts"] == attempts
        assert job["status"] == "queued"
        assert abs(seconds_from_now(db, job["run_after"]) - delay) <= TOLERANCE
        assert job["locked_until"] is None
        assert job["last_error"] == "analyzer_error"
        assert photo_row(db, image_id)["status"] == "queued"

        set_job_times(db, job_id, run_after="-1 second")


@pytest.mark.display("WRK-03 V11 attempts 4에서 실패면 작업·사진 failed")
def test_last_attempt_failure_ends_job(db, seaweedfs, make_worker):
    worker = make_worker("FailingAnalyzer")

    # 대조: attempts 3에서 실패하면 다시 queued
    third_job, third_photo = stored_processing_job(db, seaweedfs, attempts=2)
    assert worker.process_one() is True
    job = job_row(db, third_job)
    assert job["attempts"] == 3
    assert job["status"] == "queued"
    assert photo_row(db, third_photo)["status"] == "queued"

    fourth_job, fourth_photo = stored_processing_job(db, seaweedfs, attempts=3)
    assert worker.process_one() is True
    job = job_row(db, fourth_job)
    assert job["attempts"] == 4
    assert job["status"] == "failed"
    assert job["last_error"] == "analyzer_error"
    assert photo_row(db, fourth_photo)["status"] == "failed"


@pytest.mark.display("WRK-03 V30 실패 쓰기의 사진 UPDATE 예외면 작업 그대로")
def test_fail_write_rolls_back_when_photo_update_fails(db, make_queue):
    job_id, image_id = queued_photo_job(db)
    queue = make_queue()
    claimed = queue.claim()
    assert claimed is not None and claimed.id == job_id
    before = job_row(db, job_id)

    db.execute(
        """
        CREATE FUNCTION test_v30_fail_photo_update() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'test_v30 injected';
        END $$
        """
    )
    db.execute(
        "CREATE TRIGGER test_v30_fail_photo_update BEFORE UPDATE ON page_images "
        "FOR EACH ROW EXECUTE FUNCTION test_v30_fail_photo_update()"
    )
    try:
        with pytest.raises(psycopg.Error):
            queue.fail(claimed, "analyzer_error")
    finally:
        db.execute("DROP TRIGGER IF EXISTS test_v30_fail_photo_update ON page_images")
        db.execute("DROP FUNCTION IF EXISTS test_v30_fail_photo_update()")

    job = job_row(db, job_id)
    assert job["status"] == before["status"] == "processing"
    assert job["run_after"] == before["run_after"]
    assert job["last_error"] == before["last_error"]
    assert job["last_error"] is None
    assert job["locked_until"] == before["locked_until"]
    assert photo_row(db, image_id)["status"] == "processing"

    # 대조(V10): 주입이 없으면 쓴다
    make_queue().fail(claimed, "analyzer_error")

    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert abs(seconds_from_now(db, job["run_after"]) - 30) <= TOLERANCE
    assert job["locked_until"] is None
    assert job["last_error"] == "analyzer_error"
    assert photo_row(db, image_id)["status"] == "queued"


@pytest.mark.display("WRK-03 V12 다른 워커가 다시 가져가면 실패 쓰기 0행")
def test_stale_attempt_fail_writes_nothing(db, make_queue):
    job_id, image_id = queued_photo_job(db)
    first = make_queue()
    second = make_queue()

    mine = first.claim()
    assert mine is not None and mine.id == job_id and mine.attempts == 1
    set_job_times(db, job_id, locked_until="-1 second")
    theirs = second.claim()
    assert theirs is not None and theirs.id == job_id and theirs.attempts == 2

    first.fail(mine, "analyzer_error")

    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 2
    assert job["last_error"] is None
    assert photo_row(db, image_id)["status"] == "processing"

    # 대조: 지금 시도 번호의 워커는 쓴다
    second.fail(theirs, "analyzer_error")

    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "analyzer_error"
    assert photo_row(db, image_id)["status"] == "queued"


@pytest.mark.display("WRK-03 V13 매번 실패하면 정확히 4번 불리고 failed")
def test_always_failing_job_runs_four_times(db, seaweedfs, make_worker, tmp_path, monkeypatch):
    job_id, image_id = stored_photo_job(db, seaweedfs)
    calls = tmp_path / "calls.txt"
    monkeypatch.setenv(RECORD_PATH_ENV, str(calls))
    worker = make_worker("FailingAnalyzer")

    for _ in range(4):
        assert worker.process_one() is True
        set_job_times(db, job_id, run_after="-1 second")

    assert calls.read_text(encoding="utf-8").splitlines() == ["called"] * 4
    job = job_row(db, job_id)
    assert job["status"] == "failed"
    assert job["attempts"] == 4
    assert photo_row(db, image_id)["status"] == "failed"

    assert worker.process_one() is False
    assert calls.read_text(encoding="utf-8").splitlines() == ["called"] * 4


@pytest.mark.display("WRK-03 V14 제한 시간 1초에 3초 분석 → timeout")
def test_slow_analyzer_times_out(db, seaweedfs, make_worker, tmp_path, monkeypatch):
    pid_file = tmp_path / "pid.txt"
    monkeypatch.setenv(PID_PATH_ENV, str(pid_file))
    monkeypatch.setenv(SLEEP_SECONDS_ENV, "3")
    worker = make_worker("SleepingAnalyzer", {"WORKER_ANALYZE_TIMEOUT_SECONDS": "1"})
    job_id, image_id = stored_photo_job(db, seaweedfs)

    started = time.monotonic()
    assert worker.process_one() is True
    elapsed = time.monotonic() - started

    assert elapsed <= 2
    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "timeout"
    assert pid_is_gone(int(pid_file.read_text(encoding="utf-8")))
    assert photo_row(db, image_id)["ocr_confidence"] is None

    # 대조: 0.1초 분석은 제한 안에 끝난다
    monkeypatch.setenv(SLEEP_SECONDS_ENV, "0.1")
    fast_job, fast_photo = stored_photo_job(db, seaweedfs)
    assert worker.process_one() is True
    assert job_row(db, fast_job)["status"] == "done"
    assert photo_row(db, fast_photo)["ocr_confidence"] == pytest.approx(0.6)


@pytest.mark.display("WRK-03 V31 SIGTERM을 무시하는 분석기도 끝냄")
def test_sigterm_ignoring_analyzer_is_killed(db, seaweedfs, make_worker, tmp_path, monkeypatch):
    pid_file = tmp_path / "pid.txt"
    monkeypatch.setenv(PID_PATH_ENV, str(pid_file))
    monkeypatch.setenv(SLEEP_SECONDS_ENV, "30")
    worker = make_worker("SigtermIgnoringSleepingAnalyzer", {"WORKER_ANALYZE_TIMEOUT_SECONDS": "1"})
    job_id, image_id = stored_photo_job(db, seaweedfs)

    started = time.monotonic()
    assert worker.process_one() is True
    elapsed = time.monotonic() - started

    assert elapsed <= 3
    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "timeout"
    assert pid_is_gone(int(pid_file.read_text(encoding="utf-8")))
    assert photo_row(db, image_id)["ocr_confidence"] is None


@pytest.mark.display("WRK-03 V15 분석 자식이 죽으면 analyzer_crashed, 다음 작업은 처리")
def test_crashed_analyzer_then_next_job(db, seaweedfs, make_worker, monkeypatch):
    monkeypatch.setenv(CRASH_ENV, "1")
    worker = make_worker("CrashOrConfidentAnalyzer")
    job_id, image_id = stored_photo_job(db, seaweedfs)

    assert worker.process_one() is True

    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "analyzer_crashed"
    assert photo_row(db, image_id)["status"] == "queued"

    monkeypatch.setenv(CRASH_ENV, "0")
    next_job, next_photo = stored_photo_job(db, seaweedfs)
    assert worker.process_one() is True
    assert job_row(db, next_job)["status"] == "done"
    assert photo_row(db, next_photo)["status"] == "ready"


@pytest.mark.display("WRK-03 V35 결과 검사를 어기면 invalid_result")
def test_invalid_results_are_rejected(db, seaweedfs, make_worker, monkeypatch):
    worker = make_worker("ScenarioAnalyzer")
    violations = (
        "rank_5",
        "rank_1_twice",
        "mark_type_circle",
        "detected_by_foo",
        "mark_type_only",
        "mark_group_only",
        "empty_raw_text",
    )
    for scenario in violations:
        monkeypatch.setenv(SCENARIO_ENV, scenario)
        job_id, image_id = stored_photo_job(db, seaweedfs)

        assert worker.process_one() is True

        job = job_row(db, job_id)
        assert (scenario, job["status"]) == (scenario, "queued")
        assert (scenario, job["last_error"]) == (scenario, "invalid_result")
        assert (scenario, page_sentence_rows(db, image_id)) == (scenario, [])

    # 대조: llm_rank 1~4가 하나씩인 결과와 V33의 결과는 통과한다
    for scenario, count in (("ranks_1_to_4", 4), ("three_sentences", 3)):
        monkeypatch.setenv(SCENARIO_ENV, scenario)
        job_id, image_id = stored_photo_job(db, seaweedfs)

        assert worker.process_one() is True

        assert (scenario, job_row(db, job_id)["status"]) == (scenario, "done")
        assert (scenario, len(page_sentence_rows(db, image_id))) == (scenario, count)
        assert (scenario, photo_row(db, image_id)["status"]) == (scenario, "ready")


@pytest.mark.display("WRK-04 V17 저장소에 파일이 없으면 storage_not_found")
def test_missing_object_is_storage_not_found(db, seaweedfs, make_worker):
    worker = make_worker("ConfidentAnalyzer")
    image_id = insert_photo(db, status="queued", storage_key="photos/failure/missing.jpg")
    job_id = insert_analyze_job(db, image_id)

    assert worker.process_one() is True

    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "storage_not_found"
    assert photo_row(db, image_id)["status"] == "queued"

    # 대조(V16): 파일이 있으면 처리한다
    stored_job, _ = stored_photo_job(db, seaweedfs)
    assert worker.process_one() is True
    assert job_row(db, stored_job)["status"] == "done"


@pytest.mark.display("WRK-04 V18 S3_ENDPOINT가 닫힌 포트면 storage_error")
def test_unreachable_storage_is_storage_error(db, db_conninfo, make_settings):
    settings = make_settings(
        {
            "S3_ENDPOINT": "http://127.0.0.1:9",
            "WORKER_STORAGE_TIMEOUT_SECONDS": "2",
            "WORKER_ANALYZER": "support.analyzers:ConfidentAnalyzer",
        }
    )
    job_id, image_id = queued_photo_job(db)
    queue = JobQueue(db_conninfo, settings)
    try:
        started = time.monotonic()
        assert Worker(settings, queue).process_one() is True
        elapsed = time.monotonic() - started
    finally:
        queue.close()

    assert elapsed <= 2 + 2
    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert job["last_error"] == "storage_error"
    assert photo_row(db, image_id)["status"] == "queued"


@pytest.mark.display("WRK-04 V19 1000바이트 제한에 1001바이트면 too_large")
def test_too_large_object_is_not_read(db, seaweedfs, make_worker, tmp_path, monkeypatch):
    record = tmp_path / "sha256.txt"
    monkeypatch.setenv(RECORD_PATH_ENV, str(record))
    worker = make_worker("RecordingAnalyzer", {"WORKER_PHOTO_MAX_BYTES": "1000"})

    big_job, big_photo = stored_photo_job(db, seaweedfs, b"x" * 1001)
    assert worker.process_one() is True

    job = job_row(db, big_job)
    assert job["status"] == "queued"
    assert job["last_error"] == "too_large"
    assert photo_row(db, big_photo)["status"] == "queued"
    # 받지 않았으니 분석기도 불리지 않았다
    assert not record.exists()

    # 대조: 1000바이트는 받아서 처리한다
    fit_job, _ = stored_photo_job(db, seaweedfs, b"x" * 1000)
    assert worker.process_one() is True
    assert job_row(db, fit_job)["status"] == "done"
    assert record.exists()


@pytest.mark.display("WRK-05 V20 임대 10초, 간격 5,6,7이면 그 값대로")
def test_lease_and_retry_delay_follow_settings(db, make_queue):
    queue = make_queue(
        {
            "WORKER_JOB_LEASE_SECONDS": "10",
            "WORKER_RETRY_DELAYS_SECONDS": "5,6,7",
            # 제한 시간은 임대보다 짧아야 시작한다(spec "설정")
            "WORKER_ANALYZE_TIMEOUT_SECONDS": "5",
            "WORKER_EMBED_TIMEOUT_SECONDS": "5",
        }
    )
    job_id, _ = queued_photo_job(db)

    claimed = queue.claim()
    assert claimed is not None and claimed.id == job_id
    assert abs(seconds_from_now(db, job_row(db, job_id)["locked_until"]) - 10) <= TOLERANCE

    queue.fail(claimed, "analyzer_error")

    job = job_row(db, job_id)
    assert job["status"] == "queued"
    assert abs(seconds_from_now(db, job["run_after"]) - 5) <= TOLERANCE


@pytest.mark.display("WRK-03 V26 예외 메시지와 사진 바이트는 로그에 없음")
def test_logs_hold_no_secret(db, seaweedfs, make_worker, caplog):
    caplog.set_level(logging.DEBUG, logger="chaekmeokja_worker")
    restart_ids(db, "page_images", 8101)
    restart_ids(db, "processing_jobs", 7301)
    photo_bytes = b"PHOTO-BYTES-SECRET-777"
    key = "photos/failure/v26.jpg"
    put_photo(seaweedfs, key, photo_bytes)
    image_id = insert_photo(db, status="processing", storage_key=key)
    # 시도 번호가 다른 숫자와 헷갈리지 않게 attempts 2 → 가져가면 3
    job_id = insert_analyze_job(
        db, image_id, status="processing", attempts=2, run_after="-2 minutes", locked_until="-1 second"
    )
    assert (image_id, job_id) == (8101, 7301)
    worker = make_worker("FailingAnalyzer")

    assert worker.process_one() is True

    assert job_row(db, job_id)["last_error"] == "analyzer_error"
    text = caplog.text
    assert SECRET_MESSAGE not in text
    assert photo_bytes.decode() not in text
    assert repr(photo_bytes) not in text
    messages = [record.getMessage() for record in caplog.records]
    assert any(
        "7301" in message and "8101" in message and "3" in message.replace("7301", "").replace("8101", "")
        for message in messages
    )
