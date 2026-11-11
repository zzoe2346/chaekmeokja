"""OpenCV 규칙으로 형광펜·밑줄 문장 찾기(ADR 0002 규칙 먼저, ADR 0003 형광펜·진한 펜 밑줄).

1. 형광펜: HSV 색 범위 마스크(`docs/dev/experiments.md` 1차 값: 색상 22~58, 채도 42 이상).
   글자 획이 마스크에 구멍을 내므로 닫기로 메운다.
2. 밑줄: 어두운 잉크를 긴 가로 커널로 열어 긴 가로선만 남긴다. 글자 획은 한 글자 폭을 넘지 않아 빠진다.
3. 단어: 형광펜은 단어 상자의 `word_coverage` 이상이 칠해지면, 밑줄은 단어 아래 띠에서 단어 폭의 `word_coverage` 이상에
   선이 있으면 표시 단어(Müller 외 2021의 단어 50% 규칙).
4. 문장: 표시 단어 글자 수가 문장 글자 수의 `sentence_share` 이상이면 표시 문장. 두 종류가 다 넘으면 많은 쪽.

값은 모두 환경 변수로 바꿀 수 있다(`MarkSettings.from_env`).
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from dataclasses import dataclass

import cv2
import numpy as np

from chaekmeokja_worker.analysis.ocr import Word
from chaekmeokja_worker.analysis.page import Box
from chaekmeokja_worker.analysis.sentences import PageSentence

HIGHLIGHTER = "highlighter"
UNDERLINE = "underline"


@dataclass(frozen=True)
class MarkSettings:
    hue_min: int = 22
    hue_max: int = 58
    saturation_min: int = 42
    word_coverage: float = 0.5
    sentence_share: float = 0.5
    ink_value_max: int = 110  # 이보다 어두우면 잉크(검정·진한 펜)
    pen_saturation_min: int = 90  # 이보다 채도가 높고 형광펜 색이 아니면 색 펜 잉크

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> MarkSettings:
        env = os.environ if env is None else env
        base = cls()

        def read(name: str, default, cast):
            value = env.get(name, "").strip()
            return cast(value) if value else default

        return cls(
            hue_min=read("WORKER_MARK_HUE_MIN", base.hue_min, int),
            hue_max=read("WORKER_MARK_HUE_MAX", base.hue_max, int),
            saturation_min=read("WORKER_MARK_SATURATION_MIN", base.saturation_min, int),
            word_coverage=read("WORKER_MARK_WORD_COVERAGE", base.word_coverage, float),
            sentence_share=read("WORKER_MARK_SENTENCE_SHARE", base.sentence_share, float),
            ink_value_max=read("WORKER_MARK_INK_VALUE_MAX", base.ink_value_max, int),
            pen_saturation_min=read("WORKER_MARK_PEN_SATURATION_MIN", base.pen_saturation_min, int),
        )


@dataclass(frozen=True)
class Masks:
    highlighter: np.ndarray  # uint8 0/255
    underline: np.ndarray


def build_masks(rgb: np.ndarray, settings: MarkSettings) -> Masks:
    height, width = rgb.shape[:2]
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    hue, sat, val = cv2.split(hsv)

    highlight_color = cv2.inRange(hsv, (settings.hue_min, settings.saturation_min, 60), (settings.hue_max, 255, 255))
    k = _odd(max(3, round(min(height, width) * 0.008)))
    highlighter = cv2.morphologyEx(highlight_color, cv2.MORPH_CLOSE, np.ones((k, k), np.uint8))
    highlighter = cv2.morphologyEx(highlighter, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))

    in_highlight_hue = (hue >= settings.hue_min) & (hue <= settings.hue_max)
    ink = (val <= settings.ink_value_max) | ((sat >= settings.pen_saturation_min) & ~in_highlight_hue & (val < 230))
    ink = ink.astype(np.uint8) * 255
    run = max(15, round(width * 0.04))
    underline = cv2.morphologyEx(ink, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (run, 1)))
    # 손으로 그은 선은 한두 픽셀 오르내린다. 세로로 조금 이어 붙인다
    underline = cv2.dilate(underline, np.ones((3, 1), np.uint8))
    return Masks(highlighter, underline)


def word_marks(word: Word, masks: Masks, settings: MarkSettings) -> set[str]:
    height, width = masks.highlighter.shape
    found = set()

    x0, y0, x1, y1 = word.box.pixels(width, height)
    if x1 > x0 and y1 > y0:
        area = masks.highlighter[y0:y1, x0:x1]
        if np.count_nonzero(area) / area.size >= settings.word_coverage:
            found.add(HIGHLIGHTER)

    # 밑줄은 단어 아래쪽 띠에서 찾는다. 글자 아래 끝 조금 위부터 다음 줄에 닿기 전까지
    band = Box(word.box.x, word.box.bottom - word.box.h * 0.2, word.box.w, word.box.h * 0.6)
    bx0, by0, bx1, by1 = band.pixels(width, height)
    if bx1 > bx0 and by1 > by0:
        columns = np.any(masks.underline[by0:by1, bx0:bx1] > 0, axis=0)
        if np.count_nonzero(columns) / columns.size >= settings.word_coverage:
            found.add(UNDERLINE)
    return found


def sentence_marks(sentences: list[PageSentence], masks: Masks, settings: MarkSettings) -> dict[int, str]:
    """문장 번호 → 표시 종류. 표시 없는 문장은 빠진다."""
    result = {}
    for idx, sentence in enumerate(sentences):
        total = sum(len(w.text) for w in sentence.words) or 1
        share = {HIGHLIGHTER: 0, UNDERLINE: 0}
        for word in sentence.words:
            for kind in word_marks(word, masks, settings):
                share[kind] += len(word.text)
        kind, chars = max(share.items(), key=lambda item: item[1])
        if chars / total >= settings.sentence_share:
            result[idx] = kind
    return result


def detect(rgb: np.ndarray, sentences: list[PageSentence], settings: MarkSettings | None = None) -> dict[int, str]:
    settings = settings or MarkSettings.from_env()
    return sentence_marks(sentences, build_masks(rgb, settings), settings)


def _odd(n: int) -> int:
    return n if n % 2 else n + 1
