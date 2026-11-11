"""Apple Vision OCR → 줄과 단어 상자.

- macOS에서만 돈다(`pyobjc-framework-Vision`). 다른 OS에서는 `OcrUnavailable`.
- 한국어는 `accurate` 수준에서만 된다. `accurate`의 범위 상자는 단어 단위다(Apple 문서 `boundingBox(for:)`).
- Vision 좌표는 원점이 왼쪽 아래다. 여기서 왼쪽 위 원점으로 바꾼다.
"""

from __future__ import annotations

from dataclasses import dataclass

from chaekmeokja_worker.analysis.page import Box

LANGUAGES = ("ko-KR", "en-US")


class OcrUnavailable(Exception):
    """이 OS에는 Vision이 없다."""


@dataclass(frozen=True)
class Word:
    text: str
    box: Box
    line: int  # 몇 번째 줄(읽는 순서, 0부터)


@dataclass(frozen=True)
class Line:
    text: str
    confidence: float
    box: Box
    words: tuple[Word, ...]


def read_lines(image_bytes: bytes) -> list[Line]:
    """이미지 바이트(JPEG·PNG, 이미 바로 세운 것) → 위에서 아래 순서의 줄."""
    try:
        import Foundation
        import Vision
    except ImportError:
        raise OcrUnavailable() from None

    request = Vision.VNRecognizeTextRequest.alloc().init()
    request.setRecognitionLevel_(Vision.VNRequestTextRecognitionLevelAccurate)
    request.setRecognitionLanguages_(list(LANGUAGES))
    request.setUsesLanguageCorrection_(True)
    data = Foundation.NSData.dataWithBytes_length_(image_bytes, len(image_bytes))
    handler = Vision.VNImageRequestHandler.alloc().initWithData_options_(data, None)
    ok, _error = handler.performRequests_error_([request], None)
    if not ok:
        raise RuntimeError("vision_failed")

    raw = []
    for observation in request.results() or []:
        candidates = observation.topCandidates_(1)
        if not candidates:
            continue
        candidate = candidates[0]
        full = str(candidate.string())
        if not full.strip():
            continue
        raw.append((full, float(candidate.confidence()), _box(observation.boundingBox()), candidate))

    raw.sort(key=lambda r: (r[2].y, r[2].x))
    lines = []
    for index, (full, confidence, box, candidate) in enumerate(raw):
        words = tuple(Word(w, b, index) for w, b in _words(candidate, full, box, Foundation))
        lines.append(Line(full.strip(), confidence, box, words))
    return lines


def _box(rect) -> Box:
    """Vision 정규화 사각형(원점 왼쪽 아래) → Box(원점 왼쪽 위)."""
    x, y = float(rect.origin.x), float(rect.origin.y)
    w, h = float(rect.size.width), float(rect.size.height)
    return Box(x, 1.0 - y - h, w, h)


def _words(candidate, text: str, line_box: Box, Foundation) -> list[tuple[str, Box]]:
    """공백으로 나눈 단어마다 상자. Vision이 상자를 못 주면 줄 상자에서 글자 수 비율로 어림한다."""
    result = []
    position = 0
    for word in text.split():
        start = text.index(word, position)
        end = start + len(word)
        position = end
        box = None
        # NSString 범위는 UTF-16 단위다(한글은 한 글자 한 단위지만 이모지 등은 둘)
        u_start = len(text[:start].encode("utf-16-le")) // 2
        u_len = len(word.encode("utf-16-le")) // 2
        try:
            observed, _error = candidate.boundingBoxForRange_error_(Foundation.NSMakeRange(u_start, u_len), None)
        except Exception:
            observed = None
        if observed is not None:
            box = _box(observed.boundingBox())
        if box is None or box.w <= 0:
            share = len(text) or 1
            box = Box(line_box.x + line_box.w * start / share, line_box.y, line_box.w * len(word) / share, line_box.h)
        result.append((word, box))
    return result
