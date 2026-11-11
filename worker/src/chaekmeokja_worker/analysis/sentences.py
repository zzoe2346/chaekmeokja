"""OCR 줄 → 문장.

규칙(실험값, 측정으로 바꾼다):
- 줄을 읽는 순서로 이어 붙이고, 단어가 문장 부호(. ! ? … 。, 뒤에 닫는 따옴표·괄호 가능)로 끝나면 문장을 끝낸다.
- 줄 사이 간격이 보통 줄 간격의 `GAP_BREAK`배를 넘으면 문장을 끊는다(머리글·쪽 번호·문단 사이가 본문에 붙지 않게).
- 글자(한글·영문)가 `MIN_LETTERS`개보다 적은 문장(쪽 번호 등)은 버린다.
- 줄 끝 단어와 다음 줄 첫 단어는 띄어 붙인다. 책이 단어 가운데서 줄을 바꿨으면 띄어쓰기가 하나 더 들어간다(알려진 한계).

문장 상자(`bbox`): 문장 단어들을 줄마다 합친 상자(`lines`)와 그 전체 상자. 이미지 크기에 대한 비율, 원점 왼쪽 위.
"""

from __future__ import annotations

import re
import statistics
from dataclasses import dataclass

from chaekmeokja_worker.analysis.ocr import Line, Word
from chaekmeokja_worker.analysis.page import Box

GAP_BREAK = 1.8
MIN_LETTERS = 2

_END = re.compile(r"[.!?…。！？][\"'”’」』)\]]*$")
_LETTER = re.compile(r"[A-Za-z가-힣]")


@dataclass(frozen=True)
class PageSentence:
    text: str
    words: tuple[Word, ...]

    def line_boxes(self) -> list[Box]:
        by_line: dict[int, list[Box]] = {}
        for word in self.words:
            by_line.setdefault(word.line, []).append(word.box)
        return [Box.union(boxes) for _, boxes in sorted(by_line.items())]

    def bbox(self) -> dict:
        lines = self.line_boxes()
        return {**Box.union(lines).to_dict(), "lines": [b.to_dict() for b in lines]}


def split(lines: list[Line]) -> list[PageSentence]:
    breaks = _gap_breaks(lines)
    sentences: list[PageSentence] = []
    current: list[Word] = []

    def close() -> None:
        if current:
            text = " ".join(w.text for w in current)
            if len(_LETTER.findall(text)) >= MIN_LETTERS:
                sentences.append(PageSentence(text, tuple(current)))
            current.clear()

    for index, line in enumerate(lines):
        if index in breaks:
            close()
        for word in line.words:
            current.append(word)
            if _END.search(word.text):
                close()
    close()
    return sentences


def _gap_breaks(lines: list[Line]) -> set[int]:
    """앞 줄과의 간격이 커서 문장을 끊어야 하는 줄 번호."""
    if len(lines) < 3:
        return set()
    gaps = [max(lines[i].box.y - lines[i - 1].box.bottom, 0.0) for i in range(1, len(lines))]
    heights = [line.box.h for line in lines]
    typical = statistics.median_low(gaps)  # 큰 간격 몇 개가 기준을 끌어올리지 않게
    floor = statistics.median(heights) * 0.3  # 줄 간격이 아주 좁은 사진에서 작은 차이로 끊지 않게
    limit = max(typical, floor) * GAP_BREAK
    return {i for i in range(1, len(lines)) if gaps[i - 1] > limit}


def confidence(lines: list[Line]) -> float | None:
    """글자 수로 가중한 줄 신뢰도 평균. 줄이 없으면 None."""
    total = sum(len(line.text) for line in lines)
    if total == 0:
        return None
    return sum(line.confidence * len(line.text) for line in lines) / total
