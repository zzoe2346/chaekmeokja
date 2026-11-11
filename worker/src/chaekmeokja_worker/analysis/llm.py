"""LLM 호출 두 가지(Anthropic). 둘 다 문장 **번호**만 받는다. LLM이 글을 쓰지 않으니 책에 없는 문장이 생기지 않는다.

- `rank`: 글만 보고 핵심 문장을 순서대로 최대 4개(ADR 0007: 표시 정보를 주지 않는다).
- `pick_marks`: 사진과 번호 붙인 문장을 보고 표시된 문장 번호와 표시 종류.

- 답의 모양은 구조화 출력(JSON 스키마)으로 고정한다.
- 스키마로 못 거는 번호 범위·중복은 여기서 검사한다(ADR 0002 원문 대조).
- 키 `ANTHROPIC_API_KEY`, 모델 `WORKER_LLM_MODEL`(기본 `claude-haiku-5-5`),
  제한 시간 `WORKER_LLM_TIMEOUT_SECONDS`(기본 15).
- 실패하면 `LlmFailed`에 종류만 담는다. 응답 본문·키·문장은 담지 않는다.
"""

from __future__ import annotations

import base64
import json
import os

RANK_PROMPT_VERSION = "rank-v1"
PICK_PROMPT_VERSION = "pick-v1"
MAX_RANK = 4

_RANK_SYSTEM = (
    "너는 책 한 페이지의 문장 목록을 받는다. 각 문장 앞의 [번호]가 그 문장의 번호다. "
    "독자가 이 페이지에서 기억해 두면 좋을 핵심 문장을 중요한 순서로 최대 4개 골라 번호로만 답한다. "
    "머리글, 쪽 번호, 문장이 아닌 조각은 고르지 않는다."
)

_PICK_SYSTEM = (
    "너는 책 페이지 사진과, 그 사진을 OCR로 읽은 문장 목록을 받는다. 각 문장 앞의 [번호]가 그 문장의 번호다. "
    "독자가 형광펜으로 칠했거나(highlighter) 펜으로 밑줄을 그은(underline) 문장의 번호를 고른다. "
    "문장의 절반 이상에 표시가 있을 때만 고른다. 인쇄된 굵은 글씨, 그림, 책에 원래 있던 선은 표시가 아니다. "
    "표시된 문장이 없으면 빈 목록으로 답한다."
)

_RANK_SCHEMA = {
    "type": "object",
    "properties": {"picks": {"type": "array", "items": {"type": "integer"}}},
    "required": ["picks"],
    "additionalProperties": False,
}

_PICK_SCHEMA = {
    "type": "object",
    "properties": {
        "marked": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "idx": {"type": "integer"},
                    "type": {"type": "string", "enum": ["highlighter", "underline"]},
                },
                "required": ["idx", "type"],
                "additionalProperties": False,
            },
        }
    },
    "required": ["marked"],
    "additionalProperties": False,
}


class LlmFailed(Exception):
    """args[0]은 실패 종류뿐이다: `llm_unavailable`, `llm_error`, `llm_invalid`."""

    @property
    def kind(self) -> str:
        return self.args[0]


class Llm:
    def __init__(self, env=None):
        env = os.environ if env is None else env
        self._key = env.get("ANTHROPIC_API_KEY", "").strip()
        self.model = env.get("WORKER_LLM_MODEL", "").strip() or "claude-haiku-5-5"
        self._timeout = float(env.get("WORKER_LLM_TIMEOUT_SECONDS", "").strip() or 15)
        self._client = None

    @property
    def available(self) -> bool:
        return bool(self._key)

    def rank(self, texts: list[str]) -> list[int]:
        """핵심 문장 번호, 중요한 순서. 최대 4개."""
        if not texts:
            return []
        data = self._ask(_RANK_SYSTEM, [{"type": "text", "text": _numbered(texts)}], _RANK_SCHEMA, 256)
        picks = data.get("picks")
        if not isinstance(picks, list):
            raise LlmFailed("llm_invalid")
        result = []
        for idx in picks:
            # 범위 밖·중복 번호는 버린다(지어낸 번호)
            if _is_int(idx) and 0 <= idx < len(texts) and idx not in result:
                result.append(idx)
        return result[:MAX_RANK]

    def pick_marks(self, jpeg: bytes, texts: list[str]) -> dict[int, str]:
        """표시된 문장 번호 → `highlighter`·`underline`."""
        if not texts:
            return {}
        image = {
            "type": "image",
            "source": {"type": "base64", "media_type": "image/jpeg", "data": base64.standard_b64encode(jpeg).decode()},
        }
        content = [image, {"type": "text", "text": _numbered(texts)}]
        data = self._ask(_PICK_SYSTEM, content, _PICK_SCHEMA, 1024)
        marked = data.get("marked")
        if not isinstance(marked, list):
            raise LlmFailed("llm_invalid")
        result = {}
        for item in marked:
            if not isinstance(item, dict):
                continue
            idx, kind = item.get("idx"), item.get("type")
            if _is_int(idx) and 0 <= idx < len(texts) and kind in ("highlighter", "underline"):
                result.setdefault(idx, kind)
        return result

    def _ask(self, system: str, content: list[dict], schema: dict, max_tokens: int) -> dict:
        if not self.available:
            raise LlmFailed("llm_unavailable")
        import anthropic

        if self._client is None:
            # 재시도는 한 번만. 분석 제한 시간(WORKER_ANALYZE_TIMEOUT_SECONDS) 안에 끝나야 한다
            self._client = anthropic.Anthropic(api_key=self._key, timeout=self._timeout, max_retries=1)
        try:
            response = self._client.messages.create(
                model=self.model,
                max_tokens=max_tokens,
                system=system,
                thinking={"type": "disabled"},
                output_config={"effort": "low", "format": {"type": "json_schema", "schema": schema}},
                messages=[{"role": "user", "content": content}],
            )
        except anthropic.AnthropicError:
            raise LlmFailed("llm_error") from None
        if response.stop_reason in ("refusal", "max_tokens"):
            raise LlmFailed("llm_invalid")
        text = next((block.text for block in response.content if block.type == "text"), None)
        try:
            data = json.loads(text) if text else None
        except ValueError:
            data = None
        if not isinstance(data, dict):
            raise LlmFailed("llm_invalid")
        return data


def _numbered(texts: list[str]) -> str:
    return "\n".join(f"[{i}] {t}" for i, t in enumerate(texts))


def _is_int(value) -> bool:
    return isinstance(value, int) and not isinstance(value, bool)
