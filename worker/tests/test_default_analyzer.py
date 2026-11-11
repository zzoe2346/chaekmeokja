"""설정 없이 띄운 워커의 기본 분석기(WRK-09).

- `WORKER_ANALYZER`가 없거나 빈 문자열이면 RuleFirst가 돈다(spec "워커" 기본 분석기).
- 실제 PostgreSQL·SeaweedFS와 분석기 자식 프로세스로 돈다. "Vision 없음"은 `WORKER_VISION_FALLBACK=false`로 흉내 낸다.
- 추천(LLM)은 부르지 않게 `ANTHROPIC_API_KEY`를 뺀다. 자식 프로세스는 테스트 프로세스의 환경을 물려받는다.
"""

from __future__ import annotations

import inspect
import itertools
from collections.abc import Callable, Iterator, Mapping

import pytest
import support.analyzers
from support.client_ocr import book_page_with_ocr, set_client_ocr
from support.db import insert_analyze_job, insert_photo, job_row, page_sentence_rows, photo_row
from support.storage import put_photo, s3_env

from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

RULE_FIRST = "chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer"
# 문장을 만들지 않는 시험용 분석기
NO_SENTENCES = "support.analyzers:ConfidentAnalyzer"

# 그린 쪽의 형광펜 2문장·밑줄 1문장(WRK-07 V9와 같은 문장)
MARKED = {
    "남기려면 다시 꺼내 봐야 한다.": "highlighter",
    "꺼내 보는 일은 귀찮지만 효과가 크다.": "highlighter",
    "습관은 장소와 시간에 기대어 있다.": "underline",
}

_keys = itertools.count(1)


@pytest.fixture(autouse=True)
def _no_llm(monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)


@pytest.fixture
def make_worker(db_conninfo: str, make_settings: Callable[..., object], seaweedfs) -> Iterator[Callable[..., Worker]]:
    """실제 저장소를 보는 `Worker`. Vision 없음. `WORKER_ANALYZER`는 `overrides`로만 정한다."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str | None]) -> Worker:
        settings = make_settings({**s3_env(seaweedfs), "WORKER_VISION_FALLBACK": "false", **overrides})
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def analyze(db, seaweedfs, worker: Worker, data: bytes, client_ocr: dict | None) -> tuple[int, int]:
    """사진 하나를 넣고 워커가 그 작업 하나를 처리한다. (작업 id, 사진 id)."""
    key = f"photos/default-analyzer/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, data)
    image_id = insert_photo(db, status="queued", storage_key=key)
    set_client_ocr(db, image_id, client_ocr)
    job_id = insert_analyze_job(db, image_id)
    assert worker.process_one() is True
    return job_id, image_id


def texts_and_marks(db, image_id: int) -> list[tuple[str, str | None]]:
    return [(row["raw_text"], row["mark_type"]) for row in page_sentence_rows(db, image_id)]


def marked(db, image_id: int) -> dict[str, str]:
    return {text: kind for text, kind in texts_and_marks(db, image_id) if kind is not None}


@pytest.mark.display("WRK-09 V14 WORKER_ANALYZER가 없거나 빈 문자열이면 기본 분석기는 RuleFirst")
def test_default_analyzer_setting_is_rule_first(make_settings):
    unset = make_settings({"WORKER_ANALYZER": None})
    empty = make_settings({"WORKER_ANALYZER": ""})

    assert unset.analyzer == RULE_FIRST
    assert empty.analyzer == RULE_FIRST

    # 대조: 지정하면 그 분석기
    assert make_settings({"WORKER_ANALYZER": NO_SENTENCES}).analyzer == NO_SENTENCES


@pytest.mark.display("WRK-09 V14 설정 없이 띄운 워커가 client_ocr로 RuleFirst 표시 문장을 씀")
def test_worker_without_analyzer_setting_writes_marks(db, seaweedfs, make_worker):
    page, client_ocr = book_page_with_ocr()
    results = {}

    for name, value in (("변수 없음", None), ("빈 문자열", "")):
        worker = make_worker({"WORKER_ANALYZER": value})
        job_id, image_id = analyze(db, seaweedfs, worker, page, client_ocr)

        assert job_row(db, job_id)["status"] == "done", name
        assert photo_row(db, image_id)["status"] == "ready", name
        assert marked(db, image_id) == MARKED, name
        results[name] = texts_and_marks(db, image_id)

    assert results["변수 없음"] == results["빈 문자열"]

    # 대조: 문장 없는 시험용 분석기를 지정 → 같은 사진과 client_ocr에도 문장 0
    empty_worker = make_worker({"WORKER_ANALYZER": NO_SENTENCES})
    job_id, image_id = analyze(db, seaweedfs, empty_worker, page, client_ocr)

    assert job_row(db, job_id)["status"] == "done"
    assert page_sentence_rows(db, image_id) == []


def _test_analyzer_classes() -> list[type]:
    """`tests/support/analyzers.py`에 정의된 분석기 클래스(`analyze`를 가진 최상위 클래스) 모두."""
    return [
        value
        for _, value in inspect.getmembers(support.analyzers, inspect.isclass)
        if value.__module__ == support.analyzers.__name__ and callable(getattr(value, "analyze", None))
    ]


@pytest.mark.display("WRK-09 V14 시험용 분석기가 모두 analyze(image, client_ocr) 두 인자로 불림")
def test_support_analyzers_take_client_ocr():
    classes = _test_analyzer_classes()
    assert classes

    for cls in classes:
        signature = inspect.signature(cls.analyze)
        # 위치 인자 둘(사진, client_ocr)로 부를 수 있다. 부르지 않고 묶기만 본다(일부는 자거나 종료한다)
        signature.bind(object(), b"image", {"version": 1})
        signature.bind(object(), b"image", None)
