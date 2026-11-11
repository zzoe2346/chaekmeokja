"""시험용 분석기. 워커가 `WORKER_ANALYZER`(`support.analyzers:클래스`)로 불러 `spawn` 자식 프로세스에서 돌린다.

- 모두 인자 없이 만들 수 있는 최상위 클래스다.
- 자식이 한 일은 프로세스 밖(파일)으로 남긴다. 기록 파일 경로는 환경 변수 `RECORD_PATH_ENV`로 받는다.
"""

from __future__ import annotations

import hashlib
import os
import signal
import time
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

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.9)


class TwoSentencesAnalyzer:
    """`ocr_confidence: 0.8`, `TWO_SENTENCES`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.8, sentences=TWO_SENTENCES)


class ThreeSentencesAnalyzer:
    """`ocr_confidence: 0.7`, `THREE_SENTENCES`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.7, sentences=THREE_SENTENCES)


class RecordingAnalyzer:
    """받은 바이트의 sha256(16진)을 `RECORD_PATH_ENV` 파일에 쓴다."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        Path(os.environ[RECORD_PATH_ENV]).write_text(hashlib.sha256(image).hexdigest(), encoding="utf-8")
        return AnalysisResult(ocr_confidence=0.5)


# --- 단위 3(실패·재시도) 시험용 분석기. 동작 값은 환경 변수로 받는다(자식은 부모 환경을 물려받는다) ---

# 자식이 자기 pid를 쓰는 파일(V14·V31: 처리 뒤 그 pid가 살아 있지 않은지 본다)
PID_PATH_ENV = "CHAEKMEOKJA_TEST_PID_PATH"
# 자는 분석기가 잘 초(소수 가능)
SLEEP_SECONDS_ENV = "CHAEKMEOKJA_TEST_SLEEP_SECONDS"
# `CrashOrConfidentAnalyzer`: "1"이면 `os._exit(1)`
CRASH_ENV = "CHAEKMEOKJA_TEST_CRASH"
# `ScenarioAnalyzer`: `SCENARIOS`의 키
SCENARIO_ENV = "CHAEKMEOKJA_TEST_SCENARIO"

# V26: 예외 메시지. 로그·`last_error`에 실리면 안 된다
SECRET_MESSAGE = "SECRET-BODY-123"


def _append_call() -> None:
    """불린 횟수를 남긴다: `RECORD_PATH_ENV` 파일에 한 줄 덧붙인다(그 변수가 있을 때만)."""
    path = os.environ.get(RECORD_PATH_ENV)
    if path:
        with open(path, "a", encoding="utf-8") as file:
            file.write("called\n")


def _write_pid() -> None:
    path = os.environ.get(PID_PATH_ENV)
    if path:
        Path(path).write_text(str(os.getpid()), encoding="utf-8")


class FailingAnalyzer:
    """늘 `SECRET_MESSAGE` 메시지의 예외를 낸다. 불릴 때마다 기록 파일에 한 줄."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        _append_call()
        raise RuntimeError(SECRET_MESSAGE)


class SleepingAnalyzer:
    """pid를 남기고 `SLEEP_SECONDS_ENV`초 잔 뒤 `ocr_confidence: 0.6`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        _write_pid()
        time.sleep(float(os.environ[SLEEP_SECONDS_ENV]))
        return AnalysisResult(ocr_confidence=0.6)


class SigtermIgnoringSleepingAnalyzer:
    """`SIGTERM`을 무시하고, pid를 남기고 `SLEEP_SECONDS_ENV`초 잔 뒤 `ocr_confidence: 0.6`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        _write_pid()
        time.sleep(float(os.environ[SLEEP_SECONDS_ENV]))
        return AnalysisResult(ocr_confidence=0.6)


class CrashOrConfidentAnalyzer:
    """`CRASH_ENV`가 "1"이면 결과 없이 `os._exit(1)`, 아니면 `ocr_confidence: 0.9`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        if os.environ.get(CRASH_ENV) == "1":
            os._exit(1)
        return AnalysisResult(ocr_confidence=0.9)


# V35: 결과 검사를 어기는 결과 각각과, 지키는 결과
SCENARIOS: dict[str, tuple[Sentence, ...]] = {
    "rank_5": (Sentence(raw_text="문장", llm_rank=5),),
    "rank_1_twice": (Sentence(raw_text="문장 하나", llm_rank=1), Sentence(raw_text="문장 둘", llm_rank=1)),
    "mark_type_circle": (Sentence(raw_text="문장", mark_type="circle", mark_group=1, mark_detected_by="opencv"),),
    "detected_by_foo": (Sentence(raw_text="문장", mark_type="highlighter", mark_group=1, mark_detected_by="foo"),),
    "mark_type_only": (Sentence(raw_text="문장", mark_type="underline"),),
    "mark_group_only": (Sentence(raw_text="문장", mark_group=1),),
    "empty_raw_text": (Sentence(raw_text=""),),
    "ranks_1_to_4": (
        Sentence(raw_text="문장 하나", llm_rank=1),
        Sentence(raw_text="문장 둘", llm_rank=2),
        Sentence(raw_text="문장 셋", llm_rank=3),
        Sentence(raw_text="문장 넷", llm_rank=4),
    ),
    "three_sentences": THREE_SENTENCES,
}


class ScenarioAnalyzer:
    """`SCENARIO_ENV`로 고른 `SCENARIOS`의 문장들, `ocr_confidence: 0.5`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.5, sentences=SCENARIOS[os.environ[SCENARIO_ENV]])


# --- 단위 5(실행 반복) 시험용 분석기 ---


class CountingConfidentAnalyzer:
    """불릴 때마다 기록 파일에 한 줄(V22: 큐가 빈 동안 안 불렸는지 본다), `ocr_confidence: 0.9`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        _append_call()
        return AnalysisResult(ocr_confidence=0.9)


# --- 분석 실험(ANL) 시험용 분석기 ---


class LowOcrAnalyzer:
    """글자를 잘 못 읽었다는 결과: `ocr_confidence: 0.3`, `low_ocr`."""

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return AnalysisResult(ocr_confidence=0.3, low_ocr=True)
