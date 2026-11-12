"""표시 판정 규칙(WRK-10) 합성 쪽: 상대 밝기 잉크, 물결 밑줄, 최소 글자, 기본값, 종류 고르기.

- 종이와 표시는 numpy로 그린다. 글꼴이 없어도 단어 상자만 있으면 판정된다.
- 쪽은 1000×1000px. 단어 상자는 높이 0.04(40px), 밑줄은 단어 아래 끝 바로 밑(143~146px)에 긋는다.
"""

from __future__ import annotations

import dataclasses

import numpy as np
import pytest

from chaekmeokja_worker.analysis import marks
from chaekmeokja_worker.analysis.ocr import Word
from chaekmeokja_worker.analysis.page import Box
from chaekmeokja_worker.analysis.sentences import PageSentence

SIZE = 1000
ROW_Y = 0.10
WORD_H = 0.04
# 단어 아래 끝(140px) 바로 밑의 4px 선
LINE_TOP = 143
LINE_THICKNESS = 4

# OpenCV 색상 27·25, 채도 200, 밝기 250 (HSV → RGB)
YELLOW_HUE_27 = (250, 230, 54)
YELLOW_HUE_25 = (250, 217, 54)
HIGHLIGHT = YELLOW_HUE_27


def paper(value: int) -> np.ndarray:
    return np.full((SIZE, SIZE, 3), value, np.uint8)


def row_sentence(lengths: list[int], *, x0: float = 0.05, width: float = 0.07, gap: float = 0.01) -> PageSentence:
    """한 줄에 놓은 문장. 단어 i는 글자 `lengths[i]`개."""
    words = tuple(Word("가" * n, Box(x0 + (width + gap) * i, ROW_Y, width, WORD_H), 0) for i, n in enumerate(lengths))
    return PageSentence(" ".join(w.text for w in words), words)


def pixels(box: Box) -> tuple[int, int, int, int]:
    return box.pixels(SIZE, SIZE)


def paint_words(rgb: np.ndarray, words: tuple[Word, ...], color: tuple[int, int, int]) -> None:
    """단어 상자를 통째로 칠한다(형광펜)."""
    for word in words:
        x0, y0, x1, y1 = pixels(word.box)
        rgb[y0:y1, x0:x1] = color


def underline_words(rgb: np.ndarray, words: tuple[Word, ...], color: tuple[int, int, int]) -> None:
    """첫 단어 왼쪽부터 끝 단어 오른쪽까지 단어 아래에 4px 가로선."""
    x0 = pixels(words[0].box)[0]
    x1 = pixels(words[-1].box)[2]
    rgb[LINE_TOP : LINE_TOP + LINE_THICKNESS, x0:x1] = color


# --- 밑줄 잉크: 종이 밝기 대비 비율 ---


@pytest.mark.display("WRK-10 V4 어두운 종이(V 190) 위 회색 선(V 130) → underline / 선 V 160(비율 0.84) → 표시 아님")
def test_gray_line_on_dark_paper_is_underline_by_ratio():
    sentence = row_sentence([3, 3, 3])

    dark_line = paper(190)
    underline_words(dark_line, sentence.words, (130, 130, 130))
    faint_line = paper(190)
    underline_words(faint_line, sentence.words, (160, 160, 160))

    assert marks.detect(dark_line, [sentence], marks.MarkSettings()) == {0: marks.UNDERLINE}
    assert marks.detect(faint_line, [sentence], marks.MarkSettings()) == {}


@pytest.mark.display("WRK-10 V14 종이(V 245) 위 빨간 펜 선(V 196, 비율 0.8) → underline / 회색 선(V 196) → 표시 아님")
def test_red_pen_line_stays_ink_by_pen_rule():
    sentence = row_sentence([3, 3, 3])

    red_pen = paper(245)
    underline_words(red_pen, sentence.words, (196, 60, 60))
    gray = paper(245)
    underline_words(gray, sentence.words, (196, 196, 196))

    assert marks.detect(red_pen, [sentence], marks.MarkSettings()) == {0: marks.UNDERLINE}
    assert marks.detect(gray, [sentence], marks.MarkSettings()) == {}


# --- 물결 밑줄: 세로 이어 붙이기 ---


def wavy_underline(rgb: np.ndarray, words: tuple[Word, ...], color: tuple[int, int, int]) -> None:
    """4px 굵기 선이 20px(가로 커널 40px보다 짧음)마다 4px씩 오르내린다. 한 행에서 이어진 길이는 20px뿐이다."""
    x0 = pixels(words[0].box)[0]
    x1 = pixels(words[-1].box)[2]
    for i, start in enumerate(range(x0, x1, 20)):
        top = LINE_TOP + (LINE_THICKNESS if i % 2 else 0)
        rgb[top : top + LINE_THICKNESS, start : min(start + 20, x1)] = color


@pytest.mark.display("WRK-10 V5 짧게 오르내리는 물결 밑줄 → 기본값 underline / underline_vertical_join=1 → 표시 아님")
def test_wavy_underline_joins_vertically():
    sentence = row_sentence([3, 3, 3])
    rgb = paper(245)
    wavy_underline(rgb, sentence.words, (40, 40, 40))

    assert marks.detect(rgb, [sentence], marks.MarkSettings()) == {0: marks.UNDERLINE}
    assert marks.detect(rgb, [sentence], marks.MarkSettings(underline_vertical_join=1)) == {}


# --- 문장 판정: 몫 또는 최소 글자 ---


def highlighted_first_words(lengths: list[int], marked: int) -> tuple[np.ndarray, PageSentence]:
    """앞 `marked`개 단어만 형광펜으로 칠한 쪽."""
    sentence = row_sentence(lengths, width=0.08, gap=0.01)
    rgb = paper(245)
    paint_words(rgb, sentence.words[:marked], HIGHLIGHT)
    return rgb, sentence


@pytest.mark.display("WRK-10 V6 50자 문장에서 표시 16자 → 표시 / 15자 → 아님 / sentence_min_chars=0이고 16자 → 아님")
def test_sentence_min_chars():
    sixteen = [8, 8, 5, 5, 5, 5, 5, 5, 4]
    fifteen = [8, 7, 5, 5, 5, 5, 5, 5, 5]
    assert sum(sixteen) == 50 and sum(fifteen) == 50

    rgb16, sentence16 = highlighted_first_words(sixteen, 2)
    rgb15, sentence15 = highlighted_first_words(fifteen, 2)

    assert marks.detect(rgb16, [sentence16], marks.MarkSettings()) == {0: marks.HIGHLIGHTER}
    assert marks.detect(rgb15, [sentence15], marks.MarkSettings()) == {}
    assert marks.detect(rgb16, [sentence16], marks.MarkSettings(sentence_min_chars=0)) == {}


@pytest.mark.display("WRK-10 V7 10자 문장에서 표시 4자 → 표시 / 3자 → 아님 (sentence_share 0.4)")
def test_sentence_share_default():
    rgb4, sentence4 = highlighted_first_words([4, 3, 3], 1)
    rgb3, sentence3 = highlighted_first_words([3, 4, 3], 1)

    assert marks.detect(rgb4, [sentence4], marks.MarkSettings()) == {0: marks.HIGHLIGHTER}
    assert marks.detect(rgb3, [sentence3], marks.MarkSettings()) == {}


# --- 단어 판정과 형광펜 색 ---


def partly_painted_word(share: float) -> tuple[np.ndarray, Word]:
    """200×40px 단어 상자의 왼쪽 `share`만큼 높이 전체를 칠한 쪽."""
    word = Word("가나다", Box(0.1, ROW_Y, 0.2, WORD_H), 0)
    x0, y0, x1, y1 = pixels(word.box)
    rgb = paper(245)
    rgb[y0:y1, x0 : x0 + round((x1 - x0) * share)] = HIGHLIGHT
    return rgb, word


@pytest.mark.display("WRK-10 V8 단어 상자의 45%를 칠함 → highlighter / 35% → 아님 (word_coverage 0.4)")
def test_word_coverage_default():
    settings = marks.MarkSettings()
    rgb45, word45 = partly_painted_word(0.45)
    rgb35, word35 = partly_painted_word(0.35)

    assert marks.word_marks(word45, marks.build_masks(rgb45, settings), settings) == {marks.HIGHLIGHTER}
    assert marks.word_marks(word35, marks.build_masks(rgb35, settings), settings) == set()


@pytest.mark.display("WRK-10 V9 색상 27 노랑(채도 200) → highlighter / 색상 25 → 아님 (hue_min 26)")
def test_highlighter_hue_min_default():
    sentence = row_sentence([3, 3, 3])
    hue27 = paper(245)
    paint_words(hue27, sentence.words, YELLOW_HUE_27)
    hue25 = paper(245)
    paint_words(hue25, sentence.words, YELLOW_HUE_25)

    assert marks.detect(hue27, [sentence], marks.MarkSettings()) == {0: marks.HIGHLIGHTER}
    assert marks.detect(hue25, [sentence], marks.MarkSettings()) == {}


# --- 두 종류가 섞인 문장 ---


@pytest.mark.display("WRK-10 V10 20자 문장 형광펜 10자·밑줄 6자 → highlighter / 형광펜 6자·밑줄 10자 → underline")
def test_sentence_kind_with_more_chars():
    # 형광펜 5+5, 밑줄 3+3, 표시 없음 2+2 = 20자
    more_highlighter = row_sentence([5, 5, 3, 3, 2, 2])
    rgb_h = paper(245)
    paint_words(rgb_h, more_highlighter.words[0:2], HIGHLIGHT)
    underline_words(rgb_h, more_highlighter.words[2:4], (130, 130, 130))

    # 형광펜 3+3, 밑줄 5+5, 표시 없음 2+2 = 20자
    more_underline = row_sentence([3, 3, 5, 5, 2, 2])
    rgb_u = paper(245)
    paint_words(rgb_u, more_underline.words[0:2], HIGHLIGHT)
    underline_words(rgb_u, more_underline.words[2:4], (130, 130, 130))

    assert len(more_highlighter.text.replace(" ", "")) == 20
    assert len(more_underline.text.replace(" ", "")) == 20
    assert marks.detect(rgb_h, [more_highlighter], marks.MarkSettings()) == {0: marks.HIGHLIGHTER}
    assert marks.detect(rgb_u, [more_underline], marks.MarkSettings()) == {0: marks.UNDERLINE}


# --- 설정 ---


@pytest.mark.display("WRK-10 V11 from_env({})는 새 기본값, ink_value_max 칸 없음 / 여섯 변수를 주면 그 값")
def test_mark_settings_from_env():
    defaults = marks.MarkSettings.from_env({})

    assert defaults.hue_min == 26
    assert defaults.word_coverage == 0.4
    assert defaults.sentence_share == 0.4
    assert defaults.ink_ratio_max == 0.75
    assert defaults.underline_vertical_join == 5
    assert defaults.sentence_min_chars == 16
    assert "ink_value_max" not in {field.name for field in dataclasses.fields(marks.MarkSettings)}
    assert not hasattr(defaults, "ink_value_max")
    # 그대로 두는 값
    assert (defaults.hue_max, defaults.saturation_min, defaults.pen_saturation_min) == (58, 42, 90)

    given = marks.MarkSettings.from_env(
        {
            "WORKER_MARK_HUE_MIN": "24",
            "WORKER_MARK_WORD_COVERAGE": "0.45",
            "WORKER_MARK_SENTENCE_SHARE": "0.3",
            "WORKER_MARK_INK_RATIO_MAX": "0.7",
            "WORKER_MARK_UNDERLINE_VERTICAL_JOIN": "3",
            "WORKER_MARK_SENTENCE_MIN_CHARS": "12",
        }
    )

    assert given.hue_min == 24
    assert given.word_coverage == 0.45
    assert given.sentence_share == 0.3
    assert given.ink_ratio_max == 0.7
    assert given.underline_vertical_join == 3
    assert given.sentence_min_chars == 12
