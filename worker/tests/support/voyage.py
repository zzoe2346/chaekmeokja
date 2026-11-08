"""가짜 Voyage 임베딩 서버(표준 라이브러리 `http.server`). 실제 API는 부르지 않는다.

- 받은 요청(본문, 헤더)을 차례로 기록한다.
- 응답(상태 코드, 본문, 지연)은 테스트가 `reply`로 정한다. 기본은 1024개 벡터의 200이다.
- `on_next_request(fn)`: 다음 요청을 받은 순간, 응답하기 전에 `fn(받은 요청)`을 한 번 부른다.
  워커가 Voyage를 기다리는 사이에 테스트가 DB를 고치는 자리다. `fn`의 예외는 `hook_errors`에 모은다.
- 워커는 설정 `WORKER_EMBED_ENDPOINT`(= `url`)로 이 서버를 본다.
"""

from __future__ import annotations

import json
import threading
import time
from collections import deque
from collections.abc import Callable
from dataclasses import dataclass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from typing import Any

DIMENSIONS = 1024


def vector(seed: int = 0, size: int = DIMENSIONS) -> list[float]:
    """시험용 벡터. `seed`가 다르면 값이 다르다. float4로 저장해도 1e-6 안에서 같게 읽히는 값."""
    return [round(((i * 7 + seed * 13) % 101) / 101 - 0.5, 4) for i in range(size)]


@dataclass(frozen=True)
class Reply:
    status: int = 200
    body: bytes = b""
    content_type: str = "application/json"
    # 요청을 받고 응답하기 전에 잘 초
    delay: float = 0.0


def json_reply(payload: Any, status: int = 200, delay: float = 0.0) -> Reply:
    return Reply(status=status, body=json.dumps(payload).encode("utf-8"), delay=delay)


def text_reply(text: str, status: int = 200) -> Reply:
    """JSON이 아닌 본문."""
    return Reply(status=status, body=text.encode("utf-8"), content_type="text/plain")


def embedding_reply(values: list[float], status: int = 200, delay: float = 0.0) -> Reply:
    """Voyage 응답 모양 그대로: `data[0].embedding`에 벡터."""
    return json_reply(
        {
            "object": "list",
            "data": [{"object": "embedding", "embedding": values, "index": 0}],
            "model": "voyage-3.5-lite",
            "usage": {"total_tokens": 3},
        },
        status=status,
        delay=delay,
    )


@dataclass(frozen=True)
class Received:
    method: str
    path: str
    body: bytes
    # 이름은 소문자
    headers: dict[str, str]

    def json(self) -> Any:
        return json.loads(self.body.decode("utf-8"))


class FakeVoyage:
    def __init__(self) -> None:
        self.received: list[Received] = []
        self.reply: Reply = embedding_reply(vector(0))
        self.hook_errors: list[BaseException] = []
        self._hooks: deque[Callable[[Received], None]] = deque()
        self._lock = threading.Lock()
        self._server = _Server(("127.0.0.1", 0), _Handler)
        self._server.fake = self
        self._thread = threading.Thread(target=self._server.serve_forever, daemon=True)
        self._thread.start()

    @property
    def url(self) -> str:
        host, port = self._server.server_address[:2]
        return f"http://{host}:{port}/v1/embeddings"

    def on_next_request(self, fn: Callable[[Received], None]) -> None:
        """다음 요청 하나를 받은 순간(응답 전) `fn`을 부른다. 여러 번 부르면 요청 순서대로 하나씩."""
        with self._lock:
            self._hooks.append(fn)

    def close(self) -> None:
        self._server.shutdown()
        self._server.server_close()

    def _handle(self, received: Received) -> Reply:
        with self._lock:
            self.received.append(received)
            hook = self._hooks.popleft() if self._hooks else None
            reply = self.reply
        if hook is not None:
            try:
                hook(received)
            except BaseException as error:  # 테스트가 hook_errors로 본다
                self.hook_errors.append(error)
        return reply


class _Server(ThreadingHTTPServer):
    daemon_threads = True
    block_on_close = False
    fake: FakeVoyage


class _Handler(BaseHTTPRequestHandler):
    server: _Server

    def do_POST(self) -> None:  # noqa: N802 (http.server 이름)
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else b""
        received = Received(
            method="POST",
            path=self.path,
            body=body,
            headers={name.lower(): value for name, value in self.headers.items()},
        )
        reply = self.server.fake._handle(received)
        if reply.delay:
            time.sleep(reply.delay)
        try:
            self.send_response(reply.status)
            self.send_header("Content-Type", reply.content_type)
            self.send_header("Content-Length", str(len(reply.body)))
            self.end_headers()
            self.wfile.write(reply.body)
        except (BrokenPipeError, ConnectionResetError):
            # 제한 시간으로 워커가 먼저 끊음(V41)
            pass

    def log_message(self, format: str, *args: Any) -> None:
        # 요청 줄을 출력하지 않는다
        pass
