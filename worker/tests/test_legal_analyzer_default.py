"""처리방침이 "사진은 AI로 가지 않는다"고 쓰는 근거인 기본 분석기(LEGAL-01, ADR 0032).

- 기본 분석기 `RuleFirstAnalyzer`는 사진을 보내지 않는다. `LlmPickAnalyzer`는 사진을 Anthropic으로 보낸다.
- 기본값이 바뀌면 처리방침 AI 절을 먼저 고쳐야 하므로 이 테스트가 실패해야 한다.
- DB 없이 `Settings.from_env`에 필수 변수만 채운 dict를 넘긴다.
"""

from __future__ import annotations

from collections.abc import Mapping

import pytest

from chaekmeokja_worker.analyzer import load_analyzer
from chaekmeokja_worker.config import Settings

RULE_FIRST = "chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer"
LLM_PICK = "chaekmeokja_worker.analysis.analyzers:LlmPickAnalyzer"

# 기본값이 없는 변수만. 값은 시험용 자리 값
REQUIRED_ENV = {
    "POSTGRES_DB": "test",
    "POSTGRES_USER": "test",
    "POSTGRES_PASSWORD": "test",
    "S3_ACCESS_KEY": "test",
    "S3_SECRET_KEY": "test",
    "S3_BUCKET": "test",
    "VOYAGE_API_KEY": "test",
}


@pytest.fixture(autouse=True)
def _no_llm(monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)


def settings(overrides: Mapping[str, str]) -> Settings:
    return Settings.from_env({**REQUIRED_ENV, **overrides})


def class_path(analyzer: object) -> str:
    cls = type(analyzer)
    return f"{cls.__module__}:{cls.__qualname__}"


@pytest.mark.display(
    "LEGAL-01 V7 WORKER_ANALYZER가 없거나 빈 문자열이면 분석기는 RuleFirst / 대조군: LlmPick 경로를 주면 LlmPick"
)
def test_default_analyzer_does_not_send_photos():
    unset = settings({})
    empty = settings({"WORKER_ANALYZER": ""})

    assert unset.analyzer == RULE_FIRST
    assert empty.analyzer == RULE_FIRST
    assert class_path(load_analyzer(unset.analyzer)) == RULE_FIRST
    assert class_path(load_analyzer(empty.analyzer)) == RULE_FIRST

    # 대조군: 사진을 보내는 분석기를 지정하면 그것이 돈다
    llm_pick = settings({"WORKER_ANALYZER": LLM_PICK})
    assert llm_pick.analyzer == LLM_PICK
    assert class_path(load_analyzer(llm_pick.analyzer)) == LLM_PICK
