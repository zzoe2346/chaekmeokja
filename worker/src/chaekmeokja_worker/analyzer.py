"""분석기 자리(worker-foundation spec "분석기"). 실제 분석기는 `analysis/analyzers.py`.

분석은 작업마다 `spawn` 자식 프로세스에서 돈다. 결과는 파이프로 받는다.
"""

from __future__ import annotations

import importlib
import math
import multiprocessing
import os
import signal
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
    low_ocr: bool = False  # 글자를 잘 못 읽음(P-REV-03). 참이면 문장 없이 사진을 `low_ocr`로 쓴다
    # 로그용 종류(WRK-07). 글·좌표는 담지 않는다
    client_ocr_status: str | None = None  # used · missing · invalid
    ocr_engine: str | None = None  # client · vision · none


class Analyzer(Protocol):
    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        """image: 저장소의 사진 바이트. client_ocr: `page_images.client_ocr`(앱이 보낸 기기 OCR, 없으면 None)."""
        ...


class EmptyAnalyzer:
    """문장 없이 끝나는 분석기."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=None)


def load_analyzer(path: str) -> Analyzer:
    """`패키지.모듈:클래스`를 불러 인자 없이 만든다(`WORKER_ANALYZER`)."""
    module_name, _, class_name = path.partition(":")
    cls = getattr(importlib.import_module(module_name), class_name)
    return cls()


class AnalysisFailed(Exception):
    """분석이 결과 없이 끝남. args[0]은 실패 종류(`last_error`)뿐이다. 예외 메시지는 담지 않는다."""

    @property
    def kind(self) -> str:
        return self.args[0]


@dataclass(frozen=True)
class _ChildError:
    """자식이 예외를 냈다는 표시. 결과와 섞이지 않게 따로 둔 형이다(예외 메시지는 담지 않는다)."""


def _child(analyzer_path: str, image: bytes, client_ocr: dict | None, vision_fallback: bool, conn) -> None:
    """자식 프로세스: 분석하고 결과를 파이프로 보낸다. 예외면 종류 표시만 보낸다(메시지는 보내지 않는다)."""
    # 터미널의 Ctrl-C는 프로세스 묶음 전체로 간다. 멈춤은 부모가 정하므로 자식은 SIGINT를 무시한다
    signal.signal(signal.SIGINT, signal.SIG_IGN)
    # 분석기는 인자 없이 만들므로 설정은 이 자식의 환경으로 넘긴다
    os.environ["WORKER_VISION_FALLBACK"] = "true" if vision_fallback else "false"
    try:
        result = load_analyzer(analyzer_path).analyze(image, client_ocr)
    except BaseException:
        conn.send(_ChildError())
    else:
        conn.send(result)
    conn.close()


def run_in_child(
    analyzer_path: str,
    image: bytes,
    timeout: float,
    client_ocr: dict | None = None,
    vision_fallback: bool = True,
) -> AnalysisResult:
    """분석기를 `spawn` 자식 프로세스에서 돌려 결과를 받는다.

    제한 시간을 넘으면 자식을 terminate → 1초 뒤 kill하고 `timeout`. 늦게 온 결과는 읽지 않는다.
    자식이 예외를 내면 `analyzer_error`, 결과 없이 끝나면 `analyzer_crashed`, 규칙을 어긴 결과면 `invalid_result`.
    """
    ctx = multiprocessing.get_context("spawn")
    receiver, sender = ctx.Pipe(duplex=False)
    process = ctx.Process(target=_child, args=(analyzer_path, image, client_ocr, vision_fallback, sender), daemon=True)
    process.start()
    sender.close()
    try:
        if not receiver.poll(timeout):
            raise AnalysisFailed("timeout")
        try:
            message = receiver.recv()
        except (EOFError, OSError):
            raise AnalysisFailed("analyzer_crashed") from None
        except Exception:
            # 받은 바이트를 풀 수 없음(UnpicklingError, 불러올 수 없는 형 등)
            raise AnalysisFailed("invalid_result") from None
    finally:
        receiver.close()
        _stop(process)
    if isinstance(message, _ChildError):
        raise AnalysisFailed("analyzer_error")
    if not isinstance(message, AnalysisResult) or not is_valid(message):
        raise AnalysisFailed("invalid_result")
    return message


def _stop(process) -> None:
    """자식을 끝내고 회수한다. 남은 프로세스가 없게 한다."""
    process.join(0.1)
    if process.is_alive():
        process.terminate()
        process.join(1)
    if process.is_alive():
        process.kill()
        process.join()
    process.close()


_MARK_TYPES = {None, "highlighter", "underline"}
_MARK_DETECTED_BY = {None, "opencv", "llm"}
_CLIENT_OCR_STATUSES = {None, "used", "missing", "invalid"}
_OCR_ENGINES = {None, "client", "vision", "none"}


def is_valid(result: AnalysisResult) -> bool:
    """쓰기 전 결과 검사(spec "분석기" 결과 검사). 표에 값 제약이 없어 여기서 막는다.

    모양이 틀린 값(순회할 수 없는 sentences, 불리언 순위 등)도 예외 없이 False다.
    """
    try:
        return _check(result)
    except Exception:
        return False


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)


def _check(result: AnalysisResult) -> bool:
    confidence = result.ocr_confidence
    if confidence is not None and (
        isinstance(confidence, bool) or not isinstance(confidence, int | float) or not math.isfinite(confidence)
    ):
        return False
    if not isinstance(result.sentences, tuple | list) or not isinstance(result.low_ocr, bool):
        return False
    if result.low_ocr and result.sentences:
        return False
    if result.client_ocr_status not in _CLIENT_OCR_STATUSES or result.ocr_engine not in _OCR_ENGINES:
        return False
    ranks = []
    for s in result.sentences:
        if not isinstance(s, Sentence) or not isinstance(s.raw_text, str) or s.raw_text.strip() == "":
            return False
        if s.bbox is not None and not isinstance(s.bbox, dict):
            return False
        if s.llm_rank is not None:
            if not _is_int(s.llm_rank) or not 1 <= s.llm_rank <= 4:
                return False
            ranks.append(s.llm_rank)
        if s.llm_prompt_version is not None and not isinstance(s.llm_prompt_version, str):
            return False
        if s.mark_type not in _MARK_TYPES or s.mark_detected_by not in _MARK_DETECTED_BY:
            return False
        if s.mark_group is not None and not _is_int(s.mark_group):
            return False
        marks = (s.mark_type, s.mark_group, s.mark_detected_by)
        if any(m is None for m in marks) and any(m is not None for m in marks):
            return False
    return len(ranks) == len(set(ranks))
