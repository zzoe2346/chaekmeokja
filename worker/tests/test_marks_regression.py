"""실제 시험 사진 13장 회귀(WRK-10), 기본 분석기 끝까지(사진 74), 문서.

- 사진과 기기 OCR, 정답은 `tests/fixtures/marks/`. 정답은 spec "시험 사진" 절 그대로다.
- 문장은 분석기와 같은 길로 만든다: `Page.from_bytes` → `client_ocr.parse` → `sentences.split` → `marks.detect`.
- 끝까지 처리(V12)는 `test_default_analyzer.py`처럼 실제 PostgreSQL·SeaweedFS와 RuleFirst로, LLM 없이 돈다.
"""

from __future__ import annotations

import dataclasses
import itertools
import json
import os
import re
from collections.abc import Callable, Iterator, Mapping
from pathlib import Path

import numpy as np
import pytest
from support.client_ocr import set_client_ocr
from support.db import insert_analyze_job, insert_photo, job_row, page_sentence_rows
from support.storage import put_photo, s3_env

from chaekmeokja_worker.analysis import client_ocr, marks
from chaekmeokja_worker.analysis.page import Page
from chaekmeokja_worker.analysis.sentences import PageSentence, split
from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

FIXTURES = Path(__file__).resolve().parent / "fixtures" / "marks"
PHOTOS = (61, 63, 64, 65, 66, 67, 68, 69, 70, 71, 72, 73, 74)


def _answers() -> dict[int, dict[int, str]]:
    raw = json.loads((FIXTURES / "answers.json").read_text(encoding="utf-8"))
    return {int(n): {int(idx): kind for idx, kind in found.items()} for n, found in raw.items()}


ANSWERS = _answers()


def _ocr(n: int) -> dict:
    return json.loads((FIXTURES / f"p{n}.ocr.json").read_text(encoding="utf-8"))


@pytest.fixture(scope="module")
def pages() -> dict[int, tuple[np.ndarray, list[PageSentence]]]:
    """사진 번호 → (RGB, 문장 목록). 사진은 한 번만 읽는다."""
    loaded = {}
    for n in PHOTOS:
        page = Page.from_bytes((FIXTURES / f"p{n}.jpg").read_bytes())
        lines = client_ocr.parse(_ocr(n), page.width, page.height)
        assert lines is not None, n
        loaded[n] = (page.rgb(), split(lines))
    return loaded


def run(pages, settings: marks.MarkSettings) -> dict[int, dict[int, str]]:
    return {n: marks.detect(rgb, sentences, settings) for n, (rgb, sentences) in pages.items()}


def hits(found: dict[int, dict[int, str]]) -> int:
    """정답 문장 중 같은 종류로 찾은 수."""
    return sum(1 for n, answer in ANSWERS.items() for idx, kind in answer.items() if found[n].get(idx) == kind)


def false_marks(found: dict[int, dict[int, str]]) -> list[tuple[int, int, str]]:
    """정답 밖 표시(사진 번호, 문장 idx, 종류)."""
    return sorted((n, idx, kind) for n, page in found.items() for idx, kind in page.items() if idx not in ANSWERS[n])


@pytest.mark.display("WRK-10 V1 시험 사진 13장을 새 기본값으로 판정 → 정답과 같음, 26문장, 잘못 잡음 0")
def test_thirteen_photos_match_answers(pages):
    found = run(pages, marks.MarkSettings())

    for n in PHOTOS:
        assert found[n] == ANSWERS[n], n
    assert hits(found) == 26
    assert false_marks(found) == []


@pytest.mark.display("WRK-10 V2 표시 없는 사진 69·70 → 표시 문장 0개 / 대조 사진 61 → 3개")
def test_unmarked_photos_have_no_marks(pages):
    found = run({n: pages[n] for n in (61, 69, 70)}, marks.MarkSettings())

    assert found[69] == {}
    assert found[70] == {}
    assert len(found[61]) == 3


@pytest.mark.display("WRK-10 V3 바꾼 것마다 끈 대조 → 세로 잇기 25 / 최소 글자 25 / 색상 22 잘못 잡음 1 / 옛 값 13")
def test_each_change_matters(pages):
    base = marks.MarkSettings()

    no_join = run(pages, dataclasses.replace(base, underline_vertical_join=1))
    no_min_chars = run(pages, dataclasses.replace(base, sentence_min_chars=0))
    old_hue = run(pages, dataclasses.replace(base, hue_min=22))
    old_values = run(
        pages,
        dataclasses.replace(
            base, word_coverage=0.5, sentence_share=0.5, hue_min=22, underline_vertical_join=1, sentence_min_chars=0
        ),
    )

    assert hits(no_join) == 25
    assert hits(no_min_chars) == 25
    assert false_marks(old_hue) == [(70, 14, marks.HIGHLIGHTER)]
    assert hits(old_values) == 13


# --- V12: 기본 분석기로 사진 74를 끝까지 (test_default_analyzer.py와 같은 준비) ---

_keys = itertools.count(1)


@pytest.fixture(autouse=True)
def _no_llm(monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)


@pytest.fixture(autouse=True)
def _default_mark_settings(monkeypatch):
    """표시 판정은 새 기본값으로. 분석기 자식 프로세스는 이 프로세스의 환경을 물려받는다."""
    for name in [name for name in os.environ if name.startswith("WORKER_MARK_")]:
        monkeypatch.delenv(name)


@pytest.fixture
def make_worker(db_conninfo: str, make_settings: Callable[..., object], seaweedfs) -> Iterator[Callable[..., Worker]]:
    """실제 저장소를 보는 `Worker`. Vision 없음(Linux 흉내)."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str | None]) -> Worker:
        settings = make_settings({**s3_env(seaweedfs), "WORKER_VISION_FALLBACK": "false", **overrides})
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def analyze(db, seaweedfs, worker: Worker, data: bytes, ocr: dict | None) -> tuple[int, int]:
    """사진 하나를 넣고 워커가 그 작업 하나를 처리한다. (작업 id, 사진 id)."""
    key = f"photos/mark-regression/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, data)
    image_id = insert_photo(db, status="queued", storage_key=key)
    set_client_ocr(db, image_id, ocr)
    job_id = insert_analyze_job(db, image_id)
    assert worker.process_one() is True
    return job_id, image_id


@pytest.mark.display("WRK-10 V12 사진 74를 analyze_photo로 끝까지 → idx 2~5만 highlighter·opencv·같은 묶음, 작업 done")
def test_photo_74_end_to_end(db, seaweedfs, make_worker):
    worker = make_worker({"WORKER_ANALYZER": None})

    job_id, image_id = analyze(db, seaweedfs, worker, (FIXTURES / "p74.jpg").read_bytes(), _ocr(74))

    assert job_row(db, job_id)["status"] == "done"
    rows = page_sentence_rows(db, image_id)
    marked = [row for row in rows if row["mark_type"] is not None]
    assert [row["idx"] for row in marked] == [2, 3, 4, 5]
    assert all(row["mark_type"] == "highlighter" for row in marked)
    assert all(row["mark_detected_by"] == "opencv" for row in marked)
    groups = {row["mark_group"] for row in marked}
    assert len(groups) == 1
    assert None not in groups
    # 표시 아닌 행은 묶음도 없다
    assert all(row["mark_group"] is None for row in rows if row["mark_type"] is None)


# --- V13: 문서 ---


def _repo_root() -> Path:
    for folder in Path(__file__).resolve().parents:
        if (folder / "docs" / "dev").is_dir() and (folder / "CLAUDE.md").is_file():
            return folder
    raise AssertionError("저장소 루트(docs/dev, CLAUDE.md)를 찾지 못함")


REPO_ROOT = _repo_root()


def _env_lines(text: str, name: str) -> list[str]:
    """`.env.example`에서 그 변수를 정하는 줄(주석 처리한 예시 줄 포함)."""
    pattern = re.compile(rf"^\s*#?\s*{re.escape(name)}\s*=")
    return [line for line in text.splitlines() if pattern.match(line)]


@pytest.mark.display(
    "WRK-10 V13 문서: CLAUDE.md 사진 예외, experiments.md WRK-10 절, .env.example 새 변수 셋·옛 변수 없음"
)
def test_docs_follow_mark_changes():
    claude = (REPO_ROOT / "CLAUDE.md").read_text(encoding="utf-8")
    photo_lines = [line for line in claude.splitlines() if "실제 사용자 사진" in line]
    assert photo_lines
    assert any("worker/tests/fixtures/marks/" in line for line in photo_lines)

    experiments = (REPO_ROOT / "docs" / "dev" / "experiments.md").read_text(encoding="utf-8")
    assert any(line.startswith("#") and "WRK-10" in line for line in experiments.splitlines())

    env_example = (REPO_ROOT / ".env.example").read_text(encoding="utf-8")
    for name in (
        "WORKER_MARK_INK_RATIO_MAX",
        "WORKER_MARK_UNDERLINE_VERTICAL_JOIN",
        "WORKER_MARK_SENTENCE_MIN_CHARS",
    ):
        assert _env_lines(env_example, name), name
    assert "WORKER_MARK_INK_VALUE_MAX" not in env_example
