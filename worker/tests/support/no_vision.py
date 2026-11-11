"""Vision을 불러올 수 없는 워커 흉내(WRK-08 V11). `WORKER_ANALYZER=support.no_vision:NoVisionRuleFirstAnalyzer`.

분석은 `spawn` 자식 프로세스에서 돌아 테스트의 monkeypatch가 넘어가지 않는다. 그래서 자식 안에서 이 분석기를
만들 때 `sys.modules["Vision"] = None`으로 막는다. 그 뒤의 `import Vision`은 macOS에서도 `ImportError`다.
막기는 `__init__`에서만 한다. 테스트 프로세스가 이 모듈을 불러도 Vision이 막히지 않게.
"""

from __future__ import annotations

import sys

from chaekmeokja_worker.analyzer import AnalysisResult


class NoVisionRuleFirstAnalyzer:
    """Vision import를 막은 뒤의 `RuleFirstAnalyzer`."""

    def __init__(self):
        sys.modules["Vision"] = None
        from chaekmeokja_worker.analysis.analyzers import RuleFirstAnalyzer

        self._inner = RuleFirstAnalyzer()

    def analyze(self, image: bytes, client_ocr: dict | None = None) -> AnalysisResult:
        return self._inner.analyze(image, client_ocr)
