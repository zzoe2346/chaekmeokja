"""앱이 보낸 기기 OCR 결과(`page_images.client_ocr`, version 1) → 줄과 단어 상자(WRK-07, WRK-08).

모양은 docs/work/2026-11-11-worker-device-ocr/spec.md "clientOcr 모양 (version 1)".
서버가 받을 때 모양과 범위를 검사하지만(CAP-08), 옛 규칙으로 저장된 값과 DB에 직접 들어간 값이 있어 다시 본다.
서버 규칙(상한 숫자는 뺌)에 더해 단어 글을 이은 것이 줄 글과 같은지,
이미지 크기가 받은 사진을 바로 세운 크기와 같은지 본다.

하나라도 어기면 "못 씀"(None)이다. 예외를 내지 않는다. 받은 글·좌표는 어디에도 남기지 않는다.
"""

from __future__ import annotations

import math

from chaekmeokja_worker.analysis.ocr import Line, Word
from chaekmeokja_worker.analysis.page import Box

VERSION = 1
ENGINE_MAX_LENGTH = 40
IMAGE_MAX_PIXELS = 10000
# 상자 합(x + w, y + h)이 1을 넘어도 받는 부동소수 오차. 서버와 같다
BOX_TOLERANCE = 0.001


class _Unusable(Exception):
    pass


def parse(client_ocr: dict | None, width: int, height: int) -> list[Line] | None:
    """쓸 수 있으면 `ocr.read_lines`와 같은 모양의 줄(위에서 아래 순서), 없거나 못 쓰면 None.

    width·height는 받은 사진을 EXIF대로 바로 세운 픽셀 크기다.
    """
    if client_ocr is None:
        return None
    try:
        return _parse(client_ocr, width, height)
    except Exception:
        return None


def _parse(ocr, width: int, height: int) -> list[Line]:
    _require(isinstance(ocr, dict))
    _require(_int_in(ocr.get("version"), VERSION, VERSION))
    engine = ocr.get("engine")
    _require(isinstance(engine, str) and 1 <= len(engine) <= ENGINE_MAX_LENGTH)
    _require(_int_in(ocr.get("imageWidth"), 1, IMAGE_MAX_PIXELS) and ocr["imageWidth"] == width)
    _require(_int_in(ocr.get("imageHeight"), 1, IMAGE_MAX_PIXELS) and ocr["imageHeight"] == height)
    raw_lines = ocr.get("lines")
    _require(isinstance(raw_lines, list))

    read = [_line(raw) for raw in raw_lines]
    # 앱이 읽은 순서는 믿지 않고 Vision 경로(`ocr.read_lines`)처럼 위에서 아래로 다시 정렬한다
    read.sort(key=lambda r: (r[2].y, r[2].x))
    lines = []
    for index, (text, confidence, box, words) in enumerate(read):
        lines.append(Line(text, confidence, box, tuple(Word(w, b, index) for w, b in words)))
    return lines


def _line(raw) -> tuple[str, float, Box, list[tuple[str, Box]]]:
    _require(isinstance(raw, dict))
    text = raw.get("text")
    _require(isinstance(text, str) and not _is_blank(text))
    confidence = raw.get("confidence")
    _require(_is_number(confidence) and 0 <= confidence <= 1)
    box = _box(raw.get("box"))
    raw_words = raw.get("words")
    _require(isinstance(raw_words, list) and len(raw_words) >= 1)
    words = []
    for word in raw_words:
        _require(isinstance(word, dict))
        word_text = word.get("text")
        _require(isinstance(word_text, str) and word_text != "" and not any(_is_space(c) for c in word_text))
        words.append((word_text, _box(word.get("box"))))
    # 단어 글을 공백 하나로 이으면 줄 글(앞뒤 공백을 뺀 것)이어야 한다. 아니면 상자와 글이 어긋난다
    stripped = text.strip()
    _require(" ".join(w for w, _ in words) == stripped)
    return stripped, float(confidence), box, words


def _box(raw) -> Box:
    _require(isinstance(raw, dict))
    values = [raw.get(name) for name in ("x", "y", "w", "h")]
    _require(all(_is_number(v) and 0 <= v <= 1 for v in values))
    x, y, w, h = (float(v) for v in values)
    _require(w > 0 and h > 0 and x + w <= 1 + BOX_TOLERANCE and y + h <= 1 + BOX_TOLERANCE)
    return Box(x, y, w, h)


def _require(condition: bool) -> None:
    if not condition:
        raise _Unusable()


def _int_in(value, low: int, high: int) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and low <= value <= high


def _is_number(value) -> bool:
    return isinstance(value, int | float) and not isinstance(value, bool) and math.isfinite(value)


def _is_space(char: str) -> bool:
    # str.isspace는 NBSP(U+00A0)·U+2007·U+202F 같은 유니코드 공백도 참이다
    return char.isspace()


def _is_blank(text: str) -> bool:
    return all(_is_space(c) for c in text)
