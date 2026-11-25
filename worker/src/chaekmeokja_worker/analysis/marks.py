"""OpenCV 규칙으로 형광펜·밑줄 문장 찾기(ADR 0002 규칙 먼저, ADR 0003 형광펜·진한 펜 밑줄).

1. 형광펜: HSV 색 범위 마스크(색상 26~58, 채도 42 이상. WRK-10).
   글자 획이 마스크에 구멍을 내므로 닫기로 메운다.
2. 밑줄: 잉크는 종이 밝기보다 `ink_ratio_max` 배 이하로 어두운 곳, 또는 형광펜 색이 아닌 진한 색 펜.
   종이 밝기는 밝기(V)를 넓은 정사각 커널로 닫아 글자를 지운 값이라, 조명이 밝거나 어두워도 같은 기준이 된다.
   손으로 그은 선은 물결처럼 오르내리므로 세로로 `underline_vertical_join` px 이어 붙인 뒤,
   긴 가로 커널로 열어 긴 가로선만 남긴다. 글자 획은 한 글자 폭을 넘지 않아 빠진다.
3. 단어: 형광펜은 단어 상자의 `word_coverage` 이상이 칠해지면, 밑줄은 단어 아래 띠에서 단어 폭의 `word_coverage` 이상에
   선이 있으면 표시 단어(Müller 외 2021의 단어 규칙).
4. 문장: 종류마다 표시 단어 글자 수를 세고 많은 쪽 하나를 본다. 그 글자 수가 문장 글자 수의 `sentence_share` 이상이거나
   `sentence_min_chars` 이상이면 그 종류의 표시 문장(긴 문장의 인용구만 그어도 문장 전체가 표시).

WRK-10(2026-11-12)에서 고른 값. 앱으로 찍은 실제 책 사진 13장(형광펜 5, 볼펜·연필 밑줄 6, 표시 없음 2)과
기기 OCR로 정했고, 사진과 정답은 `tests/fixtures/marks/`, 회귀 검사는 `tests/test_marks_regression.py`.

- 밑줄 잉크: V ≤ 110 → V ÷ 종이 밝기 ≤ 0.75(`INK_RATIO_MAX`). 조명이 밝은 사진의 볼펜·연필 밑줄이 110보다 밝았다.
- 세로 이어 붙이기: 가로 열기 뒤 3px → 가로 열기 전 세로 5px 팽창(`UNDERLINE_VERTICAL_JOIN`).
  손 밑줄이 물결처럼 오르내려 가로 열기에서 지워졌다.
- 문장 기준: 몫 ≥ 0.5 → 많은 쪽 종류 글자의 몫 ≥ 0.4 또는 글자 ≥ 16(`SENTENCE_MIN_CHARS`).
  긴 문장에서 인용구만 그으면 몫을 못 넘었다.
- `WORD_COVERAGE`: 0.5 → 0.4. 시험 분석기에서 위 규칙과 함께 고른 값.
- `HUE_MIN`: 22 → 26. 누런 종이·그림자 쪽까지 잡았다.

종이 밝기는 V를 정사각 커널(짧은 변의 4%, 최소 31px)로 닫은 값이다. 2048px 사진 한 장에 수십 ms가 더 든다.
13장(정답 표시 문장 26개) 결과, 찾은 수 / 잘못 잡음:
- 옛 값(0.5·0.5·22, 세로 팽창 없음, 최소 글자 없음): 13 / 0
- 새 기본: 26 / 0
- 새 기본에서 세로 팽창만 끔(`1`): 25 / 0, 최소 글자만 끔(`0`): 25 / 0
- 새 기본에서 색상 최솟값만 22: 26 / 1(사진 70 문장 14, 형광펜)
- 색상 최솟값 24~28, 최소 글자 12~16에서는 결과가 같았다.
남은 걱정(굵은 글꼴의 가짜 밑줄, 쪽을 가로지르는 그림자, 주황 형광펜)은 오검출 사진이 생기면 회귀 자료에 더한다.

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
    hue_min: int = 26
    hue_max: int = 58
    saturation_min: int = 42
    word_coverage: float = 0.4
    sentence_share: float = 0.4
    pen_saturation_min: int = 90  # 이보다 채도가 높고 형광펜 색이 아니면 색 펜 잉크
    ink_ratio_max: float = 0.75  # 종이 밝기 대비 이보다 어두우면 잉크
    underline_vertical_join: int = 5  # 가로 열기 전 세로 팽창 px. 1이면 팽창 없음
    sentence_min_chars: int = 16  # 몫을 못 넘어도 표시 글자가 이 수 이상이면 표시 문장. 0이면 끔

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
            pen_saturation_min=read("WORKER_MARK_PEN_SATURATION_MIN", base.pen_saturation_min, int),
            ink_ratio_max=read("WORKER_MARK_INK_RATIO_MAX", base.ink_ratio_max, float),
            underline_vertical_join=read("WORKER_MARK_UNDERLINE_VERTICAL_JOIN", base.underline_vertical_join, int),
            sentence_min_chars=read("WORKER_MARK_SENTENCE_MIN_CHARS", base.sentence_min_chars, int),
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

    # 종이 밝기: 글자보다 넓은 커널로 닫아 어두운 획을 지운 밝기
    value = val.astype(np.float32)
    paper_k = _odd(max(31, round(min(height, width) * 0.04)))
    paper = cv2.morphologyEx(value, cv2.MORPH_CLOSE, np.ones((paper_k, paper_k), np.uint8))
    darker = value / np.maximum(paper, 1) <= settings.ink_ratio_max
    in_highlight_hue = (hue >= settings.hue_min) & (hue <= settings.hue_max)
    pen = (sat >= settings.pen_saturation_min) & ~in_highlight_hue & (val < 230)
    ink = (darker | pen).astype(np.uint8) * 255
    if settings.underline_vertical_join > 1:
        # 물결처럼 오르내리는 손 밑줄을 한 줄로 잇는다
        ink = cv2.dilate(ink, np.ones((settings.underline_vertical_join, 1), np.uint8))
    run = max(15, round(width * 0.04))
    underline = cv2.morphologyEx(ink, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_RECT, (run, 1)))
    # 남은 선을 단어 아래 띠에 닿게 세로로 조금 넓힌다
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
        long_enough = settings.sentence_min_chars > 0 and chars >= settings.sentence_min_chars
        if chars and (chars / total >= settings.sentence_share or long_enough):
            result[idx] = kind
    return result


def detect(rgb: np.ndarray, sentences: list[PageSentence], settings: MarkSettings | None = None) -> dict[int, str]:
    settings = settings or MarkSettings.from_env()
    return sentence_marks(sentences, build_masks(rgb, settings), settings)


def _odd(n: int) -> int:
    return n if n % 2 else n + 1
