"""기기 OCR(`client_ocr`, version 1) 시험 도우미(WRK-07·08).

- `book_page_with_ocr()`: `test_analysis.book_page`와 같은 글을 같은 자리에 그린 책 쪽과, 그 사진을 앱이 읽었을 때의
  `client_ocr`. 단어 상자는 Vision 없이 글을 그린 자리(PIL 글자 폭)에서 만든다. 그래서 Linux에서도 같다.
- 좌표는 앱처럼 소수 4자리로 반올림한다(spec "앱" 절).
- `set_client_ocr`: 사진 행의 `client_ocr`를 바꾼다. 서버의 사진 등록이 넣는 칸이라 테스트가 직접 쓴다.
"""

from __future__ import annotations

import copy
import io
from pathlib import Path

import psycopg
from PIL import Image, ImageDraw, ImageFont
from psycopg.types.json import Jsonb

# macOS 글꼴. 없으면(Linux) Pillow 기본 글꼴로 그린다(한글이 네모로 그려져도 표시 판별은 칠·선만 본다)
FONT = "/System/Library/Fonts/AppleSDGothicNeo.ttc"

PAGE_WIDTH = 1800
PAGE_HEIGHT = 2400
BODY_SIZE = 46
SMALL_SIZE = 32

HEADER = "습관의 힘"
BODY = (
    "우리는 매일 많은 글을 읽는다. 그러나 기억에 남는",
    "것은 적다. 남기려면 다시 꺼내 봐야 한다. 꺼내 보는",
    "일은 귀찮지만 효과가 크다. 작은 행동이 쌓여 습관이",
    "된다. 습관은 장소와 시간에 기대어 있다. 그래서 시작은",
    "작게 해야 한다. 오늘 한 문장만 다시 읽어 보자.",
)
PAGE_NUMBER = "23"


def _font(size: int):
    if Path(FONT).exists():
        return ImageFont.truetype(FONT, size)
    return ImageFont.load_default(size)


def _r(value: float) -> float:
    return round(value, 4)


def _box(x0: float, y0: float, x1: float, y1: float, width: int, height: int) -> dict:
    return {"x": _r(x0 / width), "y": _r(y0 / height), "w": _r((x1 - x0) / width), "h": _r((y1 - y0) / height)}


def _line(draw: ImageDraw.ImageDraw, font, x: int, y: int, text: str, confidence: float, width: int, height: int):
    """그린 글 한 줄의 `client_ocr` 줄. 단어 상자는 그 단어를 그린 가로 자리, 세로는 줄 글자 높이."""
    _, top, _, bottom = draw.textbbox((x, y), text, font=font)
    words = []
    position = 0
    for word in text.split():
        start = text.index(word, position)
        position = start + len(word)
        x0 = x + draw.textlength(text[:start], font=font)
        x1 = x0 + draw.textlength(word, font=font)
        words.append({"text": word, "box": _box(x0, top, x1, bottom, width, height)})
    x_end = x + draw.textlength(text, font=font)
    return {
        "text": text,
        "confidence": confidence,
        "box": _box(x, top, x_end, bottom, width, height),
        "words": words,
    }


def _span(line: dict, first: int, last: int, width: int, height: int) -> tuple[int, int, int, int]:
    """줄의 `first`~`last` 단어를 덮는 픽셀 (x0, y0, x1, y1)."""
    words = line["words"][first : last + 1]
    x0 = min(w["box"]["x"] for w in words) * width
    x1 = max(w["box"]["x"] + w["box"]["w"] for w in words) * width
    y0 = line["box"]["y"] * height
    y1 = (line["box"]["y"] + line["box"]["h"]) * height
    return round(x0), round(y0), round(x1), round(y1)


def book_page_with_ocr() -> tuple[bytes, dict]:
    """(JPEG 바이트, 그 사진의 올바른 `client_ocr`). 한국어 본문 5줄, 형광펜 2문장, 밑줄 1문장, 머리글과 쪽 번호.

    칠과 선은 글을 그린 단어 자리에 맞춰 긋는다(글꼴이 달라도 같은 문장에 표시가 가게).
    - 형광펜: 2줄 "다시 … 보는", 3줄 "일은 … 크다."
      → "남기려면 다시 꺼내 봐야 한다.", "꺼내 보는 일은 귀찮지만 효과가 크다."
    - 밑줄: 4줄 "습관은 … 있다." 아래 → "습관은 장소와 시간에 기대어 있다."
    """
    image = Image.new("RGB", (PAGE_WIDTH, PAGE_HEIGHT), (250, 248, 240))
    draw = ImageDraw.Draw(image)
    body = _font(BODY_SIZE)
    small = _font(SMALL_SIZE)
    header = _line(draw, small, 150, 120, HEADER, 0.9, PAGE_WIDTH, PAGE_HEIGHT)
    rows = [_line(draw, body, 150, 300 + i * 90, text, 0.98, PAGE_WIDTH, PAGE_HEIGHT) for i, text in enumerate(BODY)]
    number = _line(draw, small, 880, 2250, PAGE_NUMBER, 0.95, PAGE_WIDTH, PAGE_HEIGHT)

    for line, first, last in ((rows[1], 3, 8), (rows[2], 0, 3)):
        x0, y0, x1, y1 = _span(line, first, last, PAGE_WIDTH, PAGE_HEIGHT)
        draw.rectangle([x0 - 6, y0 - 6, x1 + 6, y1 + 8], fill=(250, 235, 90))
    draw.text((150, 120), HEADER, font=small, fill=(90, 90, 90))
    for i, text in enumerate(BODY):
        draw.text((150, 300 + i * 90), text, font=body, fill=(25, 25, 25))
    x0, _, x1, y1 = _span(rows[3], 1, 5, PAGE_WIDTH, PAGE_HEIGHT)
    draw.line([(x0, y1 + 10), (x1, y1 + 12)], fill=(30, 50, 160), width=5)
    draw.text((880, 2250), PAGE_NUMBER, font=small, fill=(90, 90, 90))

    out = io.BytesIO()
    image.save(out, "JPEG", quality=92)
    client_ocr = {
        "version": 1,
        "engine": "apple-vision",
        "imageWidth": PAGE_WIDTH,
        "imageHeight": PAGE_HEIGHT,
        "lines": [header, *rows, number],
    }
    return out.getvalue(), client_ocr


def with_changes(client_ocr: dict, **fields) -> dict:
    """맨 위 칸 몇 개만 바꾼 깊은 사본."""
    changed = copy.deepcopy(client_ocr)
    changed.update(fields)
    return changed


def body_line(client_ocr: dict, text: str) -> dict:
    """글이 `text`인 줄(사본이 아니라 그 dict)."""
    return next(line for line in client_ocr["lines"] if line["text"] == text)


def exif_rotated(jpeg: bytes) -> bytes:
    """픽셀을 반시계로 90° 눕히고 EXIF 방향 6(시계 90°로 세워 보라)을 적은 JPEG. 바로 세우면 원래 사진이다."""
    with Image.open(io.BytesIO(jpeg)) as upright:
        lying = upright.rotate(90, expand=True)
    exif = Image.Exif()
    exif[0x0112] = 6
    out = io.BytesIO()
    lying.save(out, "JPEG", quality=92, exif=exif)
    return out.getvalue()


def blank_page(width: int, height: int) -> bytes:
    """글도 표시도 없는 종이 JPEG."""
    out = io.BytesIO()
    Image.new("RGB", (width, height), (250, 248, 240)).save(out, "JPEG", quality=90)
    return out.getvalue()


def text_lines_ocr(width: int, height: int, lines: list[tuple[str, float]]) -> dict:
    """글과 신뢰도만 정한 줄들의 `client_ocr`. 줄마다 아래로 0.05씩, 단어 상자는 글자 수 비율로 나눈다."""
    result = []
    for index, (text, confidence) in enumerate(lines):
        y = _r(0.1 + 0.05 * index)
        x, w, h = 0.1, 0.8, 0.03
        words = []
        position = 0
        for word in text.split():
            start = text.index(word, position)
            position = start + len(word)
            words.append(
                {
                    "text": word,
                    "box": {"x": _r(x + w * start / len(text)), "y": y, "w": _r(w * len(word) / len(text)), "h": h},
                }
            )
        result.append({"text": text, "confidence": confidence, "box": {"x": x, "y": y, "w": w, "h": h}, "words": words})
    return {"version": 1, "engine": "apple-vision", "imageWidth": width, "imageHeight": height, "lines": result}


def set_client_ocr(conn: psycopg.Connection, image_id: int, client_ocr: dict | None) -> None:
    """사진 행의 `client_ocr`(jsonb). None이면 SQL NULL."""
    value = None if client_ocr is None else Jsonb(client_ocr)
    conn.execute("UPDATE page_images SET client_ocr = %s WHERE id = %s", (value, image_id))
