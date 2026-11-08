"""시험용 분석기. 워커가 `WORKER_ANALYZER`(`support.analyzers:클래스`)로 불러 `spawn` 자식 프로세스에서 돌린다.

- 모두 인자 없이 만들 수 있는 최상위 클래스다.
- 자식이 한 일은 프로세스 밖(파일)으로 남긴다. 기록 파일 경로는 환경 변수 `RECORD_PATH_ENV`로 받는다.
"""

from __future__ import annotations

import hashlib
import os
from pathlib import Path

from chaekmeokja_worker.analyzer import AnalysisResult, Sentence

RECORD_PATH_ENV = "CHAEKMEOKJA_TEST_RECORD_PATH"

# V7·V8·V9·V34가 쓰는 문장 2개
TWO_SENTENCES = (
    Sentence(raw_text="새 문장 하나"),
    Sentence(raw_text="새 문장 둘"),
)

# V33: 0번 추천 순위 1, 1번 형광펜·묶음 1·opencv, 2번 표시 없음
THREE_SENTENCES = (
    Sentence(raw_text="첫 문장", bbox={"x": 10, "y": 20, "w": 300, "h": 40}, llm_rank=1, llm_prompt_version="p1"),
    Sentence(raw_text="둘째 문장", mark_type="highlighter", mark_group=1, mark_detected_by="opencv"),
    Sentence(raw_text="셋째 문장"),
)


class ConfidentAnalyzer:
    """`ocr_confidence: 0.9`, 문장 없음."""

    def analyze(self, image: bytes) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.9)


class TwoSentencesAnalyzer:
    """`ocr_confidence: 0.8`, `TWO_SENTENCES`."""

    def analyze(self, image: bytes) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.8, sentences=TWO_SENTENCES)


class ThreeSentencesAnalyzer:
    """`ocr_confidence: 0.7`, `THREE_SENTENCES`."""

    def analyze(self, image: bytes) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.7, sentences=THREE_SENTENCES)


class RecordingAnalyzer:
    """받은 바이트의 sha256(16진)을 `RECORD_PATH_ENV` 파일에 쓴다."""

    def analyze(self, image: bytes) -> AnalysisResult:
        Path(os.environ[RECORD_PATH_ENV]).write_text(hashlib.sha256(image).hexdigest(), encoding="utf-8")
        return AnalysisResult(ocr_confidence=0.5)
