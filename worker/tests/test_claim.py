"""가져가기(WRK-01)와 임대가 끝났는데 횟수를 다 쓴 작업 끝내기(WRK-03).

"다른 워커"는 같은 DB에 연결한 두 번째 `JobQueue`다. 시각은 DB `now()` 기준 ±2초.
"""

from __future__ import annotations

import threading
from collections.abc import Callable, Iterator
from concurrent.futures import ThreadPoolExecutor

import pytest
from support.db import (
    all_rows,
    copy_run_after,
    insert_analyze_job,
    insert_embed_job,
    insert_highlight,
    insert_photo,
    job_row,
    photo_row,
    processing_photo_job,
    queued_photo_job,
    reset_to_queued,
    seconds_from_now,
)

from chaekmeokja_worker.jobs import JobQueue

LEASE_SECONDS = 60
TOLERANCE = 2


@pytest.fixture
def make_queue(db_conninfo: str, make_settings: Callable[..., object]) -> Iterator[Callable[[], JobQueue]]:
    """기본 설정의 `JobQueue`. 부를 때마다 새 큐(다른 워커)다."""
    queues: list[JobQueue] = []

    def build() -> JobQueue:
        queue = JobQueue(db_conninfo, make_settings())
        queues.append(queue)
        return queue

    yield build
    for queue in queues:
        queue.close()


@pytest.mark.display("WRK-01 V1 run_after가 지난 queued 작업 → 가져가고 작업·사진 processing")
def test_claims_queued_job_whose_run_after_passed(db, make_queue):
    queue = make_queue()

    # 대조: run_after가 1분 뒤면 가져가지 않는다
    later_job, later_photo = queued_photo_job(db, run_after="1 minute")
    assert queue.claim() is None
    assert job_row(db, later_job)["status"] == "queued"
    assert job_row(db, later_job)["attempts"] == 0
    assert photo_row(db, later_photo)["status"] == "queued"

    job_id, image_id = queued_photo_job(db, run_after="-1 second")
    claimed = queue.claim()

    assert claimed is not None
    assert claimed.id == job_id
    assert claimed.job_type == "analyze_photo"
    assert claimed.attempts == 1
    assert claimed.image_id == image_id
    assert claimed.storage_key == photo_row(db, image_id)["storage_key"]
    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 1
    assert abs(seconds_from_now(db, job["locked_until"]) - LEASE_SECONDS) <= TOLERANCE
    assert photo_row(db, image_id)["status"] == "processing"

    assert queue.claim() is None
    assert job_row(db, later_job)["status"] == "queued"
    assert job_row(db, later_job)["attempts"] == 0
    assert photo_row(db, later_photo)["status"] == "queued"


@pytest.mark.display("WRK-01 V2 임대가 끝난 processing 작업 → 다시 가져가고 attempts 3")
def test_reclaims_processing_job_whose_lease_expired(db, make_queue):
    queue = make_queue()

    # 대조: 임대가 1분 남았으면 가져가지 않는다
    leased_job, _ = processing_photo_job(db, attempts=2, locked_until="1 minute")
    assert queue.claim() is None
    assert job_row(db, leased_job)["attempts"] == 2
    assert job_row(db, leased_job)["status"] == "processing"

    job_id, image_id = processing_photo_job(db, attempts=2, locked_until="-1 second")
    claimed = queue.claim()

    assert claimed is not None
    assert claimed.id == job_id
    assert claimed.attempts == 3
    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 3
    assert abs(seconds_from_now(db, job["locked_until"]) - LEASE_SECONDS) <= TOLERANCE
    assert photo_row(db, image_id)["status"] == "processing"

    assert job_row(db, leased_job)["attempts"] == 2


@pytest.mark.display("WRK-01 V3 다섯 워커가 동시에 가져가기 → 한 작업은 하나만 받음")
def test_concurrent_claims_never_share_a_job(db, make_queue):
    workers = 5
    queues = [make_queue() for _ in range(workers)]

    def claim_all() -> list:
        barrier = threading.Barrier(workers)

        def claim(queue: JobQueue):
            barrier.wait()
            return queue.claim()

        with ThreadPoolExecutor(max_workers=workers) as pool:
            return list(pool.map(claim, queues))

    job_id, image_id = queued_photo_job(db)
    for _ in range(20):
        results = claim_all()
        got = [r for r in results if r is not None]
        assert len(got) == 1
        assert got[0].id == job_id
        assert got[0].attempts == 1
        assert job_row(db, job_id)["attempts"] == 1
        reset_to_queued(db, job_id, image_id)

    # 작업이 다섯 개면 다섯이 서로 다른 작업을 받는다
    reset_to_queued(db, job_id, image_id)
    job_ids = {job_id} | {queued_photo_job(db)[0] for _ in range(workers - 1)}
    results = claim_all()
    assert all(r is not None for r in results)
    assert {r.id for r in results} == job_ids
    assert all(job_row(db, j)["attempts"] == 1 for j in job_ids)


@pytest.mark.display("WRK-03 V4 임대가 끝났는데 attempts 4 → 가져가지 않고 failed·lease_expired")
def test_expired_job_with_all_attempts_used_fails(db, make_queue):
    queue = make_queue()

    used_job, used_photo = processing_photo_job(db, attempts=4, locked_until="-1 second")
    assert queue.claim() is None
    job = job_row(db, used_job)
    assert job["status"] == "failed"
    assert job["last_error"] == "lease_expired"
    assert job["attempts"] == 4
    assert photo_row(db, used_photo)["status"] == "failed"

    # 대조: attempts 3이면 가져가고 attempts 4
    job_id, image_id = processing_photo_job(db, attempts=3, locked_until="-1 second")
    claimed = queue.claim()
    assert claimed is not None
    assert claimed.id == job_id
    assert claimed.attempts == 4
    assert job_row(db, job_id)["status"] == "processing"
    assert job_row(db, job_id)["attempts"] == 4
    assert photo_row(db, image_id)["status"] == "processing"


@pytest.mark.display("WRK-01 V5 done·failed 작업과 registered 사진만 → 아무것도 가져가지 않음")
def test_nothing_to_claim_leaves_rows_unchanged(db, make_queue):
    queue = make_queue()
    done_photo = insert_photo(db, status="ready")
    insert_analyze_job(db, done_photo, status="done", attempts=4, run_after="-1 minute", locked_until="-1 minute")
    failed_photo = insert_photo(db, status="failed")
    insert_analyze_job(
        db,
        failed_photo,
        status="failed",
        attempts=4,
        run_after="-1 minute",
        locked_until="-1 minute",
        last_error="analyzer_error",
    )
    insert_photo(db, status="registered")
    jobs_before = all_rows(db, "processing_jobs")
    photos_before = all_rows(db, "page_images")

    assert queue.claim() is None

    assert all_rows(db, "processing_jobs") == jobs_before
    assert all_rows(db, "page_images") == photos_before


@pytest.mark.display("WRK-03 V27 attempts 4인데 임대가 남음 → failed로 바꾸지 않음")
def test_leased_job_with_all_attempts_used_is_left_alone(db, make_queue):
    queue = make_queue()
    leased_job, leased_photo = processing_photo_job(db, attempts=4, locked_until="1 minute")
    # 대조(V4): 임대가 끝난 것은 같은 가져가기에서 failed가 된다
    expired_job, expired_photo = processing_photo_job(db, attempts=4, locked_until="-1 second")

    assert queue.claim() is None

    assert job_row(db, leased_job)["status"] == "processing"
    assert job_row(db, leased_job)["last_error"] is None
    assert photo_row(db, leased_photo)["status"] == "processing"
    assert job_row(db, expired_job)["status"] == "failed"
    assert photo_row(db, expired_photo)["status"] == "failed"


@pytest.mark.display("WRK-01 V28 embed_highlight가 먼저 기다림 → 먼저 가져가고 사진 그대로")
def test_claims_embed_and_analyze_jobs_in_one_order(db, make_queue):
    queue = make_queue()
    highlight_id = insert_highlight(db, text="원래 글", edited_text="고친 글", text_version=3)
    embed_job = insert_embed_job(db, highlight_id, run_after="-1 minute")
    analyze_job, analyze_photo = queued_photo_job(db, run_after="-10 seconds")
    photos_before = all_rows(db, "page_images")

    first = queue.claim()
    assert first is not None
    assert first.id == embed_job
    assert first.job_type == "embed_highlight"
    assert first.attempts == 1
    assert first.highlight_id == highlight_id
    assert first.text == "고친 글"
    assert first.text_version == 3
    assert first.deleted is False
    assert job_row(db, embed_job)["status"] == "processing"
    assert abs(seconds_from_now(db, job_row(db, embed_job)["locked_until"]) - LEASE_SECONDS) <= TOLERANCE
    assert all_rows(db, "page_images") == photos_before
    assert photo_row(db, analyze_photo)["status"] == "queued"

    second = queue.claim()
    assert second is not None
    assert second.id == analyze_job
    assert second.job_type == "analyze_photo"
    assert photo_row(db, analyze_photo)["status"] == "processing"


@pytest.mark.display("WRK-01 V29 run_after가 이른 작업부터, 같으면 id 작은 쪽")
def test_claims_in_run_after_then_id_order(db, make_queue):
    queue = make_queue()
    # 늦은 쪽을 먼저 넣어 id 순서와 run_after 순서를 엇갈리게 한다
    recent_job, _ = queued_photo_job(db, run_after="-10 seconds")
    older_job, _ = queued_photo_job(db, run_after="-1 minute")

    first = queue.claim()
    assert first is not None
    assert first.id == older_job
    second = queue.claim()
    assert second is not None
    assert second.id == recent_job

    small_id_job, _ = queued_photo_job(db, run_after="-30 seconds")
    large_id_job, _ = queued_photo_job(db, run_after="-5 seconds")
    copy_run_after(db, small_id_job, large_id_job)

    third = queue.claim()
    assert third is not None
    assert third.id == small_id_job
    fourth = queue.claim()
    assert fourth is not None
    assert fourth.id == large_id_job


@pytest.mark.display("WRK-03 V43 embed_highlight 임대 끝·attempts 4 → failed, 사진 상태 그대로")
def test_expired_embed_job_with_all_attempts_used_fails_without_touching_photos(db, make_queue):
    queue = make_queue()
    highlight_id = insert_highlight(db, photo_status="processing")
    embed_job = insert_embed_job(
        db, highlight_id, status="processing", attempts=4, run_after="-5 minutes", locked_until="-1 second"
    )
    insert_photo(db, status="queued")
    photos_before = all_rows(db, "page_images")

    assert queue.claim() is None

    job = job_row(db, embed_job)
    assert job["status"] == "failed"
    assert job["last_error"] == "lease_expired"
    assert all_rows(db, "page_images") == photos_before
