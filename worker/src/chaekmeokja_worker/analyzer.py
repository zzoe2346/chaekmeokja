"""분석기 자리(worker-foundation spec "분석기"). 다음 워커 분석 폴더가 OCR·표시 판별·추천으로 채운다.

분석은 작업마다 `spawn` 자식 프로세스에서 돈다. 결과는 파이프로 받는다.
"""

from __future__ import annotations

import importlib
import multiprocessing
from dataclasses import dataclass
from typing import Protocol


@dataclass(frozen=True)
class Sentence:
    raw_text: str
    bbox: dict | None = None
    llm_rank: int | None = None
    llm_prompt_version: str | None = None
    mark_type: str | None = None  # highlighter · underline
    mark_group: int | None = None
    mark_detected_by: str | None = None  # opencv · llm


@dataclass(frozen=True)
class AnalysisResult:
    ocr_confidence: float | None
    sentences: tuple[Sentence, ...] = ()


class Analyzer(Protocol):
    def analyze(self, image: bytes) -> AnalysisResult: ...


class EmptyAnalyzer:
    """기본 분석기. 문장 없이 끝난다(문장 내용은 워커 분석 폴더)."""

    def analyze(self, image: bytes) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=None)


def load_analyzer(path: str) -> Analyzer:
    """`패키지.모듈:클래스`를 불러 인자 없이 만든다(`WORKER_ANALYZER`)."""
    module_name, _, class_name = path.partition(":")
    cls = getattr(importlib.import_module(module_name), class_name)
    return cls()


def _child(analyzer_path: str, image: bytes, conn) -> None:
    """자식 프로세스: 분석하고 결과를 파이프로 보낸다."""
    result = load_analyzer(analyzer_path).analyze(image)
    conn.send(result)
    conn.close()


def run_in_child(analyzer_path: str, image: bytes) -> AnalysisResult:
    """분석기를 `spawn` 자식 프로세스에서 돌려 결과를 받는다."""
    ctx = multiprocessing.get_context("spawn")
    receiver, sender = ctx.Pipe(duplex=False)
    process = ctx.Process(target=_child, args=(analyzer_path, image, sender), daemon=True)
    process.start()
    sender.close()
    try:
        return receiver.recv()
    finally:
        receiver.close()
        process.join()
