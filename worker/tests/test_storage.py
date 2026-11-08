"""사진 읽어 넘기기(WRK-04). 실제 SeaweedFS 컨테이너에 올린 바이트를 분석기가 그대로 받는다."""

from __future__ import annotations

import hashlib
import os
from collections.abc import Callable

import pytest
from chaekmeokja_worker.worker import Worker
from support.analyzers import RECORD_PATH_ENV
from support.db import insert_analyze_job, insert_photo, job_row
from support.storage import put_photo, s3_env

from chaekmeokja_worker.jobs import JobQueue


@pytest.mark.display("WRK-04 V16 분석기가 올린 바이트를 그대로 받음")
def test_analyzer_receives_stored_bytes(
    db, db_conninfo, seaweedfs, make_settings: Callable[..., object], tmp_path, monkeypatch
):
    data = os.urandom(4096)
    key = "photos/storage/v16.jpg"
    put_photo(seaweedfs, key, data)
    image_id = insert_photo(db, status="queued", storage_key=key)
    job_id = insert_analyze_job(db, image_id)
    record = tmp_path / "sha256.txt"
    monkeypatch.setenv(RECORD_PATH_ENV, str(record))
    settings = make_settings({**s3_env(seaweedfs), "WORKER_ANALYZER": "support.analyzers:RecordingAnalyzer"})
    queue = JobQueue(db_conninfo, settings)
    try:
        assert Worker(settings, queue).process_one() is True
    finally:
        queue.close()

    assert record.read_text(encoding="utf-8") == hashlib.sha256(data).hexdigest()
    assert job_row(db, job_id)["status"] == "done"
