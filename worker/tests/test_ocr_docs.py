"""OCR 결정 문서가 기기 OCR 결정(ADR 0032)과 맞는다(spec Verify "문서" V23).

- 경로는 이 파일 위치에서 저장소 루트(`docs/dev/decisions`가 있는 폴더)를 찾아 만든다. 작업 폴더에 기대지 않는다.
"""

from __future__ import annotations

import re
from pathlib import Path

import pytest


def _repo_root() -> Path:
    for folder in Path(__file__).resolve().parents:
        if (folder / "docs" / "dev" / "decisions").is_dir():
            return folder
    raise AssertionError("저장소 루트(docs/dev/decisions)를 찾지 못함")


REPO_ROOT = _repo_root()
DECISIONS = REPO_ROOT / "docs" / "dev" / "decisions"
NEW_ADR = DECISIONS / "0032-ocr-on-device.md"
OLD_ADR = DECISIONS / "0001-ocr-on-server.md"
DECISIONS_README = DECISIONS / "README.md"
OPEN_QUESTIONS = REPO_ROOT / "docs" / "open-questions.md"

# "- 상태: 대체됨(0032)" 또는 README 형식 "- 상태: 대체됨(→ 0032)"
_SUPERSEDED_BY_0032 = re.compile(r"대체됨\s*\(\s*(?:→\s*)?0032\s*\)")


def _status_line(path: Path) -> str:
    """ADR 머리의 `- 상태: …` 줄."""
    for line in path.read_text(encoding="utf-8").splitlines():
        if re.match(r"^\s*-\s*상태\s*:", line):
            return line
    raise AssertionError(f"상태 줄이 없음: {path.name}")


@pytest.mark.display("ADR 0032 V23 기기 OCR ADR이 있고 0001은 대체됨(0032), 열린 질문에 기기·서버 OCR 항목 없음")
def test_ocr_decision_docs_match_device_ocr():
    # 새 ADR 0032가 있다
    assert NEW_ADR.is_file()
    assert NEW_ADR.read_text(encoding="utf-8").lstrip().startswith("# 0032.")

    # 0001의 상태가 "대체됨(0032)", 더는 "채택"이 아님
    old_status = _status_line(OLD_ADR)
    assert _SUPERSEDED_BY_0032.search(old_status), old_status
    assert "채택" not in old_status

    # decisions/README.md 목록에 0032 줄
    readme = DECISIONS_README.read_text(encoding="utf-8")
    rows = [line for line in readme.splitlines() if line.startswith("|")]
    assert any("[0032](0032-ocr-on-device.md)" in row for row in rows)

    # open-questions.md에 "기기 OCR과 서버 OCR" 항목(목록 줄·제목)이 없음
    questions = OPEN_QUESTIONS.read_text(encoding="utf-8")
    items = [
        line
        for line in questions.splitlines()
        if re.match(r"^\s*(?:[-*]|#+)\s", line) and "기기 OCR과 서버 OCR" in line
    ]
    assert items == []
