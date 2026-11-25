"""기기 OCR 결과로 분석(WRK-07, WRK-08).

- 실제 PostgreSQL·SeaweedFS와 분석기 자식 프로세스로 돈다. 분석기는 RuleFirst다.
- "Vision 없음"은 `WORKER_VISION_FALLBACK=false`로 흉내 낸다(spec Verify "워커").
- Vision 경로와 비교하는 판정은 macOS에서만 한다. 다른 OS에서는 그 OS의 기대(Vision을 쓰지 않음)를 본다.
- 추천(LLM)은 부르지 않게 `ANTHROPIC_API_KEY`를 뺀다. 자식 프로세스는 테스트 프로세스의 환경을 물려받는다.
"""

from __future__ import annotations

import copy
import itertools
import logging
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable, Iterator, Mapping

import pytest
from support.client_ocr import (
    BODY,
    HEADER,
    PAGE_HEIGHT,
    PAGE_NUMBER,
    PAGE_WIDTH,
    blank_page,
    body_line,
    book_page_with_ocr,
    exif_rotated,
    set_client_ocr,
    text_lines_ocr,
    with_changes,
)
from support.db import (
    insert_analyze_job,
    insert_photo,
    job_row,
    page_sentence_rows,
    photo_row,
    reset_to_queued,
    restart_ids,
)
from support.process import WORKER_ROOT
from support.storage import put_photo, s3_env

from chaekmeokja_worker.analysis import client_ocr as client_ocr_rules
from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

RULE_FIRST = "chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer"
NO_VISION_RULE_FIRST = "support.no_vision:NoVisionRuleFirstAnalyzer"
ON_MAC = sys.platform == "darwin"

# 그린 쪽의 형광펜 2문장·밑줄 1문장(ANL-06 V1과 같은 문장)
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
    """실제 저장소를 보는 `Worker`. 기본은 RuleFirst, Vision 없음(`WORKER_VISION_FALLBACK=false`)."""
    queues: list[JobQueue] = []

    def build(overrides: Mapping[str, str] | None = None) -> Worker:
        settings = make_settings(
            {
                **s3_env(seaweedfs),
                "WORKER_ANALYZER": RULE_FIRST,
                "WORKER_VISION_FALLBACK": "false",
                **(overrides or {}),
            }
        )
        queue = JobQueue(db_conninfo, settings)
        queues.append(queue)
        return Worker(settings, queue)

    yield build
    for queue in queues:
        queue.close()


def photo_job(db, seaweedfs, data: bytes, client_ocr: dict | None) -> tuple[int, int]:
    """저장소에 바이트가 있고 `client_ocr`를 가진 `queued` 사진과 그 분석 작업. (작업 id, 사진 id)."""
    key = f"photos/client-ocr/{next(_keys)}.jpg"
    put_photo(seaweedfs, key, data)
    image_id = insert_photo(db, status="queued", storage_key=key)
    set_client_ocr(db, image_id, client_ocr)
    return insert_analyze_job(db, image_id), image_id


def analyze(db, seaweedfs, worker: Worker, data: bytes, client_ocr: dict | None) -> tuple[int, int]:
    """사진 하나를 넣고 워커가 그 작업 하나를 처리한다. (작업 id, 사진 id)."""
    job_id, image_id = photo_job(db, seaweedfs, data, client_ocr)
    assert worker.process_one() is True
    return job_id, image_id


def texts_and_marks(db, image_id: int) -> list[tuple[str, str | None]]:
    """그 사진의 페이지 문장 (글, 표시 종류)를 `idx` 순으로."""
    return [(row["raw_text"], row["mark_type"]) for row in page_sentence_rows(db, image_id)]


def marked(db, image_id: int) -> dict[str, str]:
    return {text: kind for text, kind in texts_and_marks(db, image_id) if kind is not None}


def sentence_count(db, image_id: int) -> int:
    return len(page_sentence_rows(db, image_id))


@pytest.mark.display("WRK-07 V9 Vision 없이 client_ocr로 형광펜 2·밑줄 1")
def test_client_ocr_finds_marks_without_vision(db, seaweedfs, make_worker):
    page, client_ocr = book_page_with_ocr()
    worker = make_worker()

    job_id, image_id = analyze(db, seaweedfs, worker, page, client_ocr)

    assert job_row(db, job_id)["status"] == "done"
    assert photo_row(db, image_id)["status"] == "ready"
    assert marked(db, image_id) == MARKED
    by_client = texts_and_marks(db, image_id)

    # 대조: "남기려면 다시 꺼내 봐야 한다."의 단어 상자를 칠하지 않은 1줄 자리로 옮긴다(줄 상자·글은 그대로)
    moved = copy.deepcopy(client_ocr)
    source, target = body_line(moved, BODY[1]), body_line(moved, BODY[0])
    for word in source["words"][2:7]:  # 남기려면 다시 꺼내 봐야 한다.
        word["box"]["y"] = target["box"]["y"]
        word["box"]["h"] = target["box"]["h"]
    _, moved_id = analyze(db, seaweedfs, worker, page, moved)

    assert photo_row(db, moved_id)["status"] == "ready"
    assert ("남기려면 다시 꺼내 봐야 한다.", None) in texts_and_marks(db, moved_id)
    assert marked(db, moved_id) == {
        "꺼내 보는 일은 귀찮지만 효과가 크다.": "highlighter",
        "습관은 장소와 시간에 기대어 있다.": "underline",
    }

    # 줄 순서를 뒤섞어도 위에서 아래로 다시 정렬해 같은 결과
    shuffled = copy.deepcopy(client_ocr)
    lines = shuffled["lines"]
    shuffled["lines"] = [lines[i] for i in (4, 0, 6, 2, 5, 1, 3)]
    assert [line["text"] for line in shuffled["lines"]] != [line["text"] for line in client_ocr["lines"]]
    _, shuffled_id = analyze(db, seaweedfs, worker, page, shuffled)

    assert photo_row(db, shuffled_id)["status"] == "ready"
    assert texts_and_marks(db, shuffled_id) == by_client

    if ON_MAC:
        # 같은 사진을 Vision 경로로(client_ocr 없음, Vision 켬) → 같은 문장 글과 표시
        vision_worker = make_worker({"WORKER_VISION_FALLBACK": "true"})
        _, vision_id = analyze(db, seaweedfs, vision_worker, page, None)

        assert photo_row(db, vision_id)["status"] == "ready"
        assert texts_and_marks(db, vision_id) == by_client


@pytest.mark.display("WRK-07 V10 ocr_confidence는 줄 신뢰도의 글자 수 가중 평균")
def test_confidence_is_weighted_by_line_chars(db, seaweedfs, make_worker):
    long_text = "우리는 매일 글을 읽고 마음에 남은 문장 하나를 골라 공책에 적어 둔다."
    short_text = "그래서 잘 남는다."
    assert (len(long_text), len(short_text)) == (40, 10)
    page = blank_page(1000, 1400)
    worker = make_worker()

    job_id, image_id = analyze(
        db, seaweedfs, worker, page, text_lines_ocr(1000, 1400, [(long_text, 1.0), (short_text, 0.4)])
    )

    assert job_row(db, job_id)["status"] == "done"
    photo = photo_row(db, image_id)
    assert photo["status"] == "ready"
    assert photo["ocr_confidence"] == pytest.approx((40 * 1.0 + 10 * 0.4) / 50)
    assert sentence_count(db, image_id) > 0

    # 모든 줄 0.5 → 낮은 인식(P-REV-03), 문장 없음
    low_job_id, low_id = analyze(
        db, seaweedfs, worker, page, text_lines_ocr(1000, 1400, [(long_text, 0.5), (short_text, 0.5)])
    )

    assert job_row(db, low_job_id)["status"] == "done"
    assert photo_row(db, low_id)["status"] == "low_ocr"
    assert sentence_count(db, low_id) == 0


@pytest.mark.display("WRK-08 V11 client_ocr가 없으면 Vision 없는 워커는 low_ocr로 끝")
def test_missing_client_ocr_is_low_ocr(db, seaweedfs, make_worker):
    page, client_ocr = book_page_with_ocr()
    worker = make_worker()

    job_id, image_id = analyze(db, seaweedfs, worker, page, None)

    job = job_row(db, job_id)
    assert job["status"] == "done"
    assert job["last_error"] is None
    assert photo_row(db, image_id)["status"] == "low_ocr"
    assert sentence_count(db, image_id) == 0

    # 같은 사진에 올바른 client_ocr → ready, 문장 있음
    reset_to_queued(db, job_id, image_id)
    set_client_ocr(db, image_id, client_ocr)
    assert worker.process_one() is True

    assert job_row(db, job_id)["status"] == "done"
    assert photo_row(db, image_id)["status"] == "ready"
    assert sentence_count(db, image_id) > 0

    # Vision을 불러올 수 없는 워커 + 대신하기 켬(기본) + client_ocr 없음 → 실패가 아니라 low_ocr
    no_vision = make_worker({"WORKER_ANALYZER": NO_VISION_RULE_FIRST, "WORKER_VISION_FALLBACK": None})
    fallback_job_id, fallback_id = analyze(db, seaweedfs, no_vision, page, None)

    fallback_job = job_row(db, fallback_job_id)
    assert fallback_job["status"] == "done"
    assert fallback_job["last_error"] is None
    assert photo_row(db, fallback_id)["status"] == "low_ocr"
    assert sentence_count(db, fallback_id) == 0


@pytest.mark.display("WRK-08 V12 못 쓰는 client_ocr는 low_ocr, 고친 값은 ready")
def test_unusable_client_ocr_is_low_ocr(db, seaweedfs, make_worker):
    page, client_ocr = book_page_with_ocr()
    out_of_range = copy.deepcopy(client_ocr)
    body_line(out_of_range, BODY[0])["words"][0]["box"].update({"x": 0.6, "w": 0.5})
    words_differ = copy.deepcopy(client_ocr)
    body_line(words_differ, BODY[0])["words"][0]["text"] = "우리가"
    unusable = {
        "옛 모양": {"engine": "vision", "text": "우리는 매일 많은 글을 읽는다."},
        "version 2": with_changes(client_ocr, version=2),
        "상자 범위 밖": out_of_range,
        "imageWidth만 다름": with_changes(client_ocr, imageWidth=1536),
        "imageHeight만 다름": with_changes(client_ocr, imageHeight=2048),
        "단어 글을 이은 것이 줄 글과 다름": words_differ,
    }
    worker = make_worker()

    for name, value in unusable.items():
        assert client_ocr_rules.parse(value, PAGE_WIDTH, PAGE_HEIGHT) is None, name
        job_id, image_id = analyze(db, seaweedfs, worker, page, value)

        assert job_row(db, job_id)["status"] == "done", name
        assert photo_row(db, image_id)["status"] == "low_ocr", name
        assert sentence_count(db, image_id) == 0, name

    # 고친 값 → ready
    parsed = client_ocr_rules.parse(client_ocr, PAGE_WIDTH, PAGE_HEIGHT)
    assert parsed is not None
    assert [line.text for line in parsed] == [HEADER, *BODY, PAGE_NUMBER]
    job_id, image_id = analyze(db, seaweedfs, worker, page, client_ocr)

    assert job_row(db, job_id)["status"] == "done"
    assert photo_row(db, image_id)["status"] == "ready"

    # EXIF 회전 사진(픽셀은 2400×1800로 누워 있고, 바로 세우면 1800×2400)
    rotated = exif_rotated(page)
    _, upright_id = analyze(db, seaweedfs, worker, rotated, client_ocr)

    assert photo_row(db, upright_id)["status"] == "ready"

    swapped = with_changes(client_ocr, imageWidth=PAGE_HEIGHT, imageHeight=PAGE_WIDTH)
    swapped_job_id, swapped_id = analyze(db, seaweedfs, worker, rotated, swapped)

    assert job_row(db, swapped_job_id)["status"] == "done"
    assert photo_row(db, swapped_id)["status"] == "low_ocr"


@pytest.mark.display("WRK-08 V13 macOS는 Vision 켬이면 Vision이 대신, 끔이면 low_ocr")
def test_vision_fallback_on_mac(db, seaweedfs, make_worker):
    page, client_ocr = book_page_with_ocr()
    version_2 = with_changes(client_ocr, version=2)
    vision_on = make_worker({"WORKER_VISION_FALLBACK": "true"})
    vision_off = make_worker({"WORKER_VISION_FALLBACK": "false"})
    # Vision이 없는 OS에서는 켜져 있어도 쓰지 않는다(spec "설정")
    expected_on = "ready" if ON_MAC else "low_ocr"

    for name, value in (("client_ocr 없음", None), ("version 2", version_2)):
        on_job_id, on_id = analyze(db, seaweedfs, vision_on, page, value)

        assert job_row(db, on_job_id)["status"] == "done", name
        assert photo_row(db, on_id)["status"] == expected_on, name
        if ON_MAC:
            assert sentence_count(db, on_id) > 0, name

        off_job_id, off_id = analyze(db, seaweedfs, vision_off, page, value)

        assert job_row(db, off_job_id)["status"] == "done", name
        assert photo_row(db, off_id)["status"] == "low_ocr", name
        assert sentence_count(db, off_id) == 0, name


def _coordinates(client_ocr: dict) -> set[str]:
    """줄·단어 상자의 좌표 숫자 글(소수 넷째 자리까지 있는 것. 0.1 같은 짧은 숫자는 다른 숫자와 겹친다)."""
    values = set()
    for line in client_ocr["lines"]:
        for box in [line["box"], *(word["box"] for word in line["words"])]:
            values.update(str(v) for v in box.values() if len(str(v)) >= 6)
    return values


@pytest.mark.display("WRK-07 V15 로그에 사진 ID와 client_ocr 종류만, 글·좌표 없음")
def test_logs_hold_kind_not_text(db, seaweedfs, make_worker, caplog):
    caplog.set_level(logging.DEBUG, logger="chaekmeokja_worker")
    restart_ids(db, "page_images", 9301)
    page, client_ocr = book_page_with_ocr()
    secret_line = "SECRET-OCR-LINE-55 비밀 문장"
    worker = make_worker()

    _, used_id = analyze(db, seaweedfs, worker, page, client_ocr)
    _, invalid_id = analyze(db, seaweedfs, worker, page, {"engine": "vision", "text": secret_line})
    _, version_2_id = analyze(db, seaweedfs, worker, page, with_changes(client_ocr, version=2))
    _, missing_id = analyze(db, seaweedfs, worker, page, None)
    assert (used_id, invalid_id, version_2_id, missing_id) == (9301, 9302, 9303, 9304)

    messages = [record.getMessage() for record in caplog.records]

    def logged(image_id: int, *parts: str) -> bool:
        pattern = re.compile(rf"\bimage_id={image_id}\b")
        return any(pattern.search(m) and all(p in m.split() for p in parts) for m in messages)

    assert logged(used_id, "client_ocr=used", "ocr=client")
    assert logged(invalid_id, "client_ocr=invalid", "ocr=none")
    assert logged(version_2_id, "client_ocr=invalid", "ocr=none")
    assert logged(missing_id, "client_ocr=missing", "ocr=none")

    text = caplog.text
    assert secret_line not in text
    assert "SECRET-OCR-LINE-55" not in text
    hangul = re.compile(r"[가-힣]")
    # 쪽 번호 "23" 같은 숫자 줄·단어는 작업 id·ms와 겹칠 수 있어 한글이 든 것만 본다
    for line in client_ocr["lines"]:
        if hangul.search(line["text"]):
            assert line["text"] not in text
        for word in (w["text"] for w in line["words"] if hangul.search(w["text"])):
            assert word not in text
    coordinates = _coordinates(client_ocr)
    assert coordinates
    for value in coordinates:
        assert value not in text, value


def _resolved(platform: str) -> set[str]:
    """`uv pip compile`로 그 플랫폼의 의존성을 풀어 패키지 이름(소문자)들."""
    uv = os.environ.get("UV") or shutil.which("uv")
    assert uv, "uv를 찾지 못함"
    completed = subprocess.run(
        [
            uv,
            "pip",
            "compile",
            "pyproject.toml",
            "--python-platform",
            platform,
            "--python-version",
            "3.12",
            "--no-header",
            "--no-annotate",
            "--quiet",
        ],
        cwd=WORKER_ROOT,
        capture_output=True,
        text=True,
        timeout=300,
    )
    assert completed.returncode == 0, completed.stderr
    names = set()
    for line in completed.stdout.splitlines():
        line = line.strip()
        if line and not line.startswith("#"):
            names.add(re.split(r"[=<>!~ ;\[]", line, maxsplit=1)[0].lower())
    return names


@pytest.mark.display("WRK-07 V16 Linux로 풀면 pyobjc 없음, opencv-python-headless 있음")
def test_linux_dependencies_have_no_pyobjc():
    linux = _resolved("x86_64-unknown-linux-gnu")

    assert "opencv-python-headless" in linux
    assert not any(name.startswith("pyobjc") for name in linux)

    mac = _resolved("aarch64-apple-darwin")

    assert "pyobjc-framework-vision" in mac
