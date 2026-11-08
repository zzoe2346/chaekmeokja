"""문장 임베딩(Voyage HTTP, ADR 0025, worker-foundation spec "임베딩").

- 보내는 것은 문장 글뿐이다. 사용자 ID, 이메일, 책 제목은 보내지 않는다.
- HTTP 클라이언트 재시도는 쓰지 않는다. 재시도는 큐가 한다(WRK-03).
- 응답은 그대로 믿지 않는다. 모양과 벡터 길이를 본다(위험: 외부호출).
"""

from __future__ import annotations

import math

import httpx

from chaekmeokja_worker.config import Settings

DIMENSIONS = 1024


class EmbedFailed(Exception):
    """임베딩을 만들지 못함. args[0]은 실패 종류(`last_error`)뿐이다. 응답 본문·키는 담지 않는다."""

    @property
    def kind(self) -> str:
        return self.args[0]


class Embedder:
    def __init__(self, settings: Settings):
        self._endpoint = settings.embed_endpoint
        self._model = settings.embed_model
        self._key = settings.voyage_api_key
        self._timeout = httpx.Timeout(settings.embed_timeout_seconds)

    @property
    def model(self) -> str:
        return self._model

    def embed(self, text: str) -> list[float]:
        try:
            response = httpx.post(
                self._endpoint,
                json={"input": [text], "model": self._model},
                headers={"Authorization": f"Bearer {self._key}"},
                timeout=self._timeout,
            )
        except httpx.TimeoutException:
            raise EmbedFailed("embedding_timeout") from None
        except (httpx.HTTPError, httpx.InvalidURL, ValueError):
            # 연결 오류, 잘못된 주소(설정) 등
            raise EmbedFailed("embedding_error") from None
        # 4xx(키 오류 포함)도 다시 시도한다. 횟수를 다 쓰면 failed로 남아 보인다
        if not 200 <= response.status_code < 300:
            raise EmbedFailed("embedding_error")
        vector = _vector_of(response)
        if vector is None:
            raise EmbedFailed("embedding_error")
        return vector


def _vector_of(response: httpx.Response) -> list[float] | None:
    """응답의 `data[0].embedding`. 모양이 다르거나 길이가 1024가 아니면 None."""
    try:
        values = response.json()["data"][0]["embedding"]
    except (ValueError, KeyError, IndexError, TypeError):
        return None
    if not isinstance(values, list) or len(values) != DIMENSIONS:
        return None
    for value in values:
        if isinstance(value, bool) or not isinstance(value, int | float) or not math.isfinite(value):
            return None
    return [float(value) for value in values]
