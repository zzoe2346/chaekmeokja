"""바꿔 끼우는 분석기 세 가지. `WORKER_ANALYZER`에 아래 경로를 넣고 워커를 다시 켠다.

| 분석기 | 표시 판별 | 경로 |
| --- | --- | --- |
| `OcrOnlyAnalyzer` | 하지 않음(사람이 고름) | `chaekmeokja_worker.analysis.analyzers:OcrOnlyAnalyzer` |
| `RuleFirstAnalyzer` | OpenCV 규칙 | `chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer` |
| `LlmPickAnalyzer` | LLM이 문장 번호를 고름 | `chaekmeokja_worker.analysis.analyzers:LlmPickAnalyzer` |

기본(`WORKER_ANALYZER`가 없거나 빈 문자열)은 `RuleFirstAnalyzer`다(ADR 0032).

`LlmPickAnalyzer`만 사진을 Anthropic으로 보낸다.
처리방침(`docs/legal/privacy.md` AI 절)은 "사진 파일은 보내지 않음"이므로,
운영에서 이 분석기를 켜려면 처리방침을 먼저 고친다.

셋 다 같은 OCR과 문장 나누기를 쓴다. 추천 순위(글만 보는 LLM, ADR 0007)는 분석에서 고르지 않는다(LLM 호출 없음).
사용자가 되짚어 보기에서 "AI 추천 받기"를 누르면 서버가 넣은 `rank_photo` 작업이 `Llm.rank`로 고른다.
`compare.py`는 `rank`와 `with_ranks`로 바로 붙여 본다.

OCR은 앱이 보낸 기기 OCR 결과(`client_ocr`, ADR 0032)다. 없거나 못 쓰면 `WORKER_VISION_FALLBACK`(기본 켬)이고
Vision이 있는 OS(macOS)일 때만 Apple Vision으로 대신하고, 아니면 문장 없이 `low_ocr`(WRK-08).
LLM이 실패하면 추천(과 LlmPick의 표시)만 비고 문장은 저장한다(P-JOB-03).

낮은 인식(P-REV-03): 신뢰도 평균이 `WORKER_LOW_OCR_CONFIDENCE`(0.6) 미만이거나 읽은 글자가
`WORKER_LOW_OCR_MIN_CHARS`(30) 미만이면 문장 없이 `low_ocr`.
"""

from __future__ import annotations

import logging
import os
from dataclasses import dataclass, replace

from chaekmeokja_worker.analysis import client_ocr as client_ocr_rules
from chaekmeokja_worker.analysis import marks, sentences
from chaekmeokja_worker.analysis.llm import RANK_PROMPT_VERSION, Llm, LlmFailed
from chaekmeokja_worker.analysis.ocr import Line, OcrUnavailable, read_lines
from chaekmeokja_worker.analysis.page import Page
from chaekmeokja_worker.analysis.sentences import PageSentence
from chaekmeokja_worker.analyzer import AnalysisResult, Sentence

# 실패 종류와 숫자만 남긴다. 문장 글·사진은 남기지 않는다
log = logging.getLogger("chaekmeokja_worker.analysis")

# Claude는 긴 변 2,576px보다 크면 줄여서 본다(Claude 4.7 이후 모델). 미리 줄여 보내는 바이트를 줄인다
LLM_IMAGE_EDGE = 2576

OPENCV = "opencv"
LLM = "llm"


@dataclass(frozen=True)
class Detected:
    """표시 판별 결과: 문장 번호 → (종류, 찾은 방법)."""

    marks: dict[int, tuple[str, str]]


class _Base:
    """OCR → 문장 → (표시) → 추천 → `AnalysisResult`."""

    def __init__(self):
        self.llm = Llm()
        self.low_confidence = float(os.environ.get("WORKER_LOW_OCR_CONFIDENCE", "").strip() or 0.6)
        self.low_min_chars = int(os.environ.get("WORKER_LOW_OCR_MIN_CHARS", "").strip() or 30)
        # 워커가 `Settings.vision_fallback`을 자식 환경에 넣어 준다(analyzer.run_in_child)
        self.vision_fallback = os.environ.get("WORKER_VISION_FALLBACK", "").strip().lower() != "false"

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        page = Page.from_bytes(image)
        lines = client_ocr_rules.parse(client_ocr, page.width, page.height)
        if lines is not None:
            status, engine = "used", "client"
        else:
            status = "missing" if client_ocr is None else "invalid"
            lines, engine = self._fallback(page)
        found = sentences.split(lines)
        confidence = sentences.confidence(lines)
        chars = sum(len(s.text.replace(" ", "")) for s in found)
        if confidence is None or confidence < self.low_confidence or chars < self.low_min_chars:
            return AnalysisResult(
                ocr_confidence=confidence or 0.0, low_ocr=True, client_ocr_status=status, ocr_engine=engine
            )

        detected = self.detect(page, found)
        built = _build(found, detected, [])
        return AnalysisResult(
            ocr_confidence=confidence,
            sentences=built,
            client_ocr_status=status,
            ocr_engine=engine,
        )

    def _fallback(self, page: Page) -> tuple[list[Line], str]:
        """기기 OCR을 못 쓸 때. Vision을 쓸 수 있으면 Vision 줄, 아니면 빈 줄(→ `low_ocr`)."""
        if not self.vision_fallback:
            return [], "none"
        try:
            return read_lines(page.jpeg(quality=95)), "vision"
        except OcrUnavailable:
            return [], "none"

    def detect(self, page: Page, found: list[PageSentence]) -> Detected:
        return Detected({})

    def rank(self, texts: list[str]) -> list[int]:
        """도구용(`compare.py`). 키가 없거나 실패하면 빈 목록."""
        if not self.llm.available:
            return []
        try:
            return self.llm.rank(texts)
        except LlmFailed as failure:
            log.warning("rank failed kind=%s sentences=%d", failure.kind, len(texts))
            return []


class OcrOnlyAnalyzer(_Base):
    """방안 D: 표시를 찾지 않는다. 사용자가 되짚어 보기에서 고른다."""


class RuleFirstAnalyzer(_Base):
    """방안 A: OpenCV 색·선 규칙(`marks.py`)."""

    def detect(self, page: Page, found: list[PageSentence]) -> Detected:
        kinds = marks.detect(page.rgb(), found)
        return Detected({idx: (kind, OPENCV) for idx, kind in kinds.items()})


class LlmPickAnalyzer(_Base):
    """방안 B: 사진과 번호 붙인 문장을 주고 표시된 문장 번호만 받는다. 키가 없거나 실패하면 표시 없음."""

    def detect(self, page: Page, found: list[PageSentence]) -> Detected:
        if not self.llm.available:
            log.warning("pick skipped kind=llm_unavailable")
            return Detected({})
        try:
            kinds = self.llm.pick_marks(page.jpeg(max_edge=LLM_IMAGE_EDGE, quality=85), [s.text for s in found])
        except LlmFailed as failure:
            log.warning("pick failed kind=%s sentences=%d", failure.kind, len(found))
            return Detected({})
        return Detected({idx: (kind, LLM) for idx, kind in kinds.items()})


def with_ranks(result: AnalysisResult, ranks: list[int]) -> AnalysisResult:
    """분석 결과의 문장에 추천 순위를 붙인다(도구가 한 번에 볼 때)."""
    rank_of = {idx: position + 1 for position, idx in enumerate(ranks)}
    sentences = tuple(
        replace(
            s,
            llm_rank=rank_of.get(idx),
            llm_prompt_version=RANK_PROMPT_VERSION if idx in rank_of else None,
        )
        for idx, s in enumerate(result.sentences)
    )
    return replace(result, sentences=sentences)


def _build(found: list[PageSentence], detected: Detected, ranks: list[int]) -> tuple[Sentence, ...]:
    rank_of = {idx: position + 1 for position, idx in enumerate(ranks)}
    groups = _groups(len(found), detected.marks)
    result = []
    for idx, sentence in enumerate(found):
        mark = detected.marks.get(idx)
        rank = rank_of.get(idx)
        result.append(
            Sentence(
                raw_text=sentence.text,
                bbox=sentence.bbox(),
                llm_rank=rank,
                llm_prompt_version=RANK_PROMPT_VERSION if rank else None,
                mark_type=mark[0] if mark else None,
                mark_group=groups.get(idx),
                mark_detected_by=mark[1] if mark else None,
            )
        )
    return tuple(result)


def _groups(count: int, found: dict[int, tuple[str, str]]) -> dict[int, int]:
    """이어진 같은 종류 표시 문장은 같은 묶음 번호(1부터). 서버가 `idx` 연속으로 다시 나눈다(P-REV-01)."""
    groups = {}
    group, previous = 0, None
    for idx in range(count):
        mark = found.get(idx)
        if mark is None:
            previous = None
            continue
        if previous is None or previous != mark[0]:
            group += 1
        groups[idx] = group
        previous = mark[0]
    return groups
