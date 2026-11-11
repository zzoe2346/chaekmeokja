"""분석 결과 완료 쓰기(WRK-02).

"다른 워커"는 같은 DB에 연결한 두 번째 `JobQueue`다. 사진은 실제 SeaweedFS 컨테이너에 올린다.
"""

from __future__ import annotations

import itertools
from collections.abc import Callable, Iterator

import psycopg
import pytest
from support.analyzers import THREE_SENTENCES, TWO_SENTENCES
from support.db import (
    all_rows,
    insert_analyze_job,
    insert_page_sentences,
    insert_photo,
    job_row,
    page_sentence_rows,
    photo_row,
    processing_photo_job,
    queued_photo_job,
    set_job_times,
)
from support.storage import put_photo, s3_env

from chaekmeokja_worker.analyzer import AnalysisResult
from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

_keys = itertools.count(1)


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


@pytest.fixture
def make_worker(db_conninfo: str, make_settings: Callable[..., object], seaweedfs) -> Iterator[Callable[[str], Worker]]:
    """실제 저장소를 보고, `support.analyzers`의 분석기를 쓰는 `Worker(settings, queue)`."""
    queues: list[JobQueue] = []

    def build(analyzer: str) -> Worker:
        settings = make_settings({**s3_env(seaweedfs), "WORKER_ANALYZER": f"support.analyzers:{analyzer}"})
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def stored_photo(db, seaweedfs, *, status: str = "queued") -> int:
    """저장소에 바이트가 있는 사진. 사진 id."""
    key = f"photos/complete/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    return insert_photo(db, status=status, storage_key=key)


@pytest.mark.display("WRK-02 V6 ocr_confidence 0.9 → 작업 done, 사진 ready")
def test_completes_job_and_photo(db, seaweedfs, make_worker):
    image_id = stored_photo(db, seaweedfs)
    job_id = insert_analyze_job(db, image_id)
    worker = make_worker("ConfidentAnalyzer")

    assert worker.process_one() is True

    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["locked_until"] is None
    photo = photo_row(db, image_id)
    assert photo["status"] == "ready"
    assert photo["ocr_confidence"] == pytest.approx(0.9)


@pytest.mark.display("WRK-02 V7 다른 워커가 다시 가져가면 완료 쓰기 0행")
def test_stale_attempt_writes_nothing(db, make_queue):
    job_id, image_id = queued_photo_job(db)
    first = make_queue()
    second = make_queue()
    result = AnalysisResult(ocr_confidence=0.9, sentences=TWO_SENTENCES)

    mine = first.claim()
    assert mine is not None and mine.id == job_id and mine.attempts == 1
    set_job_times(db, job_id, locked_until="-1 second")
    theirs = second.claim()
    assert theirs is not None and theirs.id == job_id and theirs.attempts == 2

    first.complete_analyze(mine, result)

    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 2
    photo = photo_row(db, image_id)
    assert photo["status"] == "processing"
    assert photo["ocr_confidence"] is None
    assert page_sentence_rows(db, image_id) == []

    # 대조(V6): 지금 시도 번호의 워커는 쓴다
    second.complete_analyze(theirs, result)

    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["locked_until"] is None
    photo = photo_row(db, image_id)
    assert photo["status"] == "ready"
    assert photo["ocr_confidence"] == pytest.approx(0.9)
    assert [row["raw_text"] for row in page_sentence_rows(db, image_id)] == ["새 문장 하나", "새 문장 둘"]


@pytest.mark.display("WRK-02 V8 작업 행이 지워지면 쓰기 없이 다음으로")
def test_deleted_job_writes_nothing_and_moves_on(db, make_queue):
    job_id, image_id = queued_photo_job(db)
    queue = make_queue()

    claimed = queue.claim()
    assert claimed is not None and claimed.id == job_id
    db.execute("DELETE FROM processing_jobs WHERE id = %s", (job_id,))
    photo_before = photo_row(db, image_id)

    queue.complete_analyze(claimed, AnalysisResult(ocr_confidence=0.9, sentences=TWO_SENTENCES))

    assert photo_row(db, image_id) == photo_before
    assert page_sentence_rows(db, image_id) == []
    assert all_rows(db, "processing_jobs") == []

    next_job_id, next_image_id = queued_photo_job(db)
    next_claimed = queue.claim()
    assert next_claimed is not None
    assert next_claimed.id == next_job_id
    assert next_claimed.image_id == next_image_id


@pytest.mark.display("WRK-02 V9 사진 쓰기 예외면 작업도 되돌림")
def test_photo_write_failure_rolls_back_job(db, make_queue):
    job_id, image_id = queued_photo_job(db)
    queue = make_queue()
    result = AnalysisResult(ocr_confidence=0.9, sentences=TWO_SENTENCES)
    claimed = queue.claim()
    assert claimed is not None and claimed.id == job_id

    db.execute(
        """
        CREATE FUNCTION test_v9_fail_photo_update() RETURNS trigger LANGUAGE plpgsql AS $$
        BEGIN
            RAISE EXCEPTION 'test_v9 injected';
        END $$
        """
    )
    db.execute(
        "CREATE TRIGGER test_v9_fail_photo_update BEFORE UPDATE ON page_images "
        "FOR EACH ROW EXECUTE FUNCTION test_v9_fail_photo_update()"
    )
    try:
        with pytest.raises(psycopg.Error):
            queue.complete_analyze(claimed, result)
    finally:
        db.execute("DROP TRIGGER IF EXISTS test_v9_fail_photo_update ON page_images")
        db.execute("DROP FUNCTION IF EXISTS test_v9_fail_photo_update()")

    job = job_row(db, job_id)
    assert job["status"] == "processing"
    assert job["attempts"] == 1
    assert page_sentence_rows(db, image_id) == []
    photo = photo_row(db, image_id)
    assert photo["status"] == "processing"
    assert photo["ocr_confidence"] is None

    # 대조(V6): 주입이 없으면 쓴다
    make_queue().complete_analyze(claimed, result)

    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["locked_until"] is None
    photo = photo_row(db, image_id)
    assert photo["status"] == "ready"
    assert photo["ocr_confidence"] == pytest.approx(0.9)


@pytest.mark.display("WRK-02 V33 문장 3개를 낸 값 그대로 저장")
def test_saves_sentences_as_given(db, seaweedfs, make_worker):
    image_id = stored_photo(db, seaweedfs)
    insert_analyze_job(db, image_id)
    worker = make_worker("ThreeSentencesAnalyzer")

    assert worker.process_one() is True

    rows = page_sentence_rows(db, image_id)
    assert len(rows) == 3
    assert [row["idx"] for row in rows] == [0, 1, 2]
    for row, sentence in zip(rows, THREE_SENTENCES, strict=True):
        assert row["raw_text"] == sentence.raw_text
        assert row["bbox"] == sentence.bbox
        assert row["llm_rank"] == sentence.llm_rank
        assert row["llm_prompt_version"] == sentence.llm_prompt_version
        assert row["mark_type"] == sentence.mark_type
        assert row["mark_group"] == sentence.mark_group
        assert row["mark_detected_by"] == sentence.mark_detected_by
    assert rows[0]["llm_rank"] == 1
    assert (rows[1]["mark_type"], rows[1]["mark_group"], rows[1]["mark_detected_by"]) == ("highlighter", 1, "opencv")
    assert (rows[2]["llm_rank"], rows[2]["mark_type"], rows[2]["mark_group"], rows[2]["mark_detected_by"]) == (
        None,
        None,
        None,
        None,
    )
    assert photo_row(db, image_id)["status"] == "ready"


@pytest.mark.display("WRK-02 V34 다시 처리하면 옛 문장 5행을 바꿈")
def test_reprocessing_replaces_old_sentences(db, seaweedfs, make_worker):
    key = "photos/complete/reprocess.jpg"
    put_photo(seaweedfs, key, b"photo-bytes")
    image_id = insert_photo(db, status="processing", storage_key=key)
    job_id = insert_analyze_job(
        db, image_id, status="processing", attempts=1, run_after="-2 minutes", locked_until="-1 second"
    )
    insert_page_sentences(db, image_id, ["옛 0", "옛 1", "옛 2", "옛 3", "옛 4"])
    _, other_image_id = processing_photo_job(db, attempts=1, locked_until="10 minutes")
    insert_page_sentences(db, other_image_id, ["다른 0", "다른 1", "다른 2"])
    other_before = page_sentence_rows(db, other_image_id)
    worker = make_worker("TwoSentencesAnalyzer")

    assert worker.process_one() is True

    assert job_row(db, job_id)["status"] == "done"
    rows = page_sentence_rows(db, image_id)
    assert [(row["idx"], row["raw_text"]) for row in rows] == [(0, "새 문장 하나"), (1, "새 문장 둘")]
    assert page_sentence_rows(db, other_image_id) == other_before


@pytest.mark.display("ANL-01 V1 low_ocr 결과 → 사진 low_ocr, 옛 문장 지움")
def test_low_ocr_result_marks_photo_and_clears_sentences(db, seaweedfs, make_worker):
    image_id = stored_photo(db, seaweedfs)
    insert_page_sentences(db, image_id, ["옛 문장"])
    insert_analyze_job(db, image_id)
    worker = make_worker("LowOcrAnalyzer")

    assert worker.process_one() is True

    photo = photo_row(db, image_id)
    assert photo["status"] == "low_ocr"
    assert photo["ocr_confidence"] == pytest.approx(0.3)
    assert page_sentence_rows(db, image_id) == []
