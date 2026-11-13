"""워커 실행(worker-foundation spec "실행"). `cd worker && uv run --env-file ../.env python -m chaekmeokja_worker`

- 반복: 가져가기 → 없으면 idle-sleep 쉬기 → 있으면 처리. 한 프로세스는 한 번에 작업 하나다.
- SIGTERM·SIGINT: 멈춤 표시만 한다. 처리 중인 작업은 끝까지 하고, 새로 가져가지 않고 종료 코드 0.
- 설정이 틀리면 변수 이름만 적고 종료 코드 2. 값은 출력하지 않는다.
- DB 연결 오류는 프로세스를 죽이지 않는다. 오류 종류를 남기고 쉬었다 다시 연결한다.
"""

from __future__ import annotations

import logging
import signal
import sys
import threading

import psycopg

from chaekmeokja_worker.config import ConfigError, Settings
from chaekmeokja_worker.jobs import JobQueue
from chaekmeokja_worker.worker import Worker

log = logging.getLogger("chaekmeokja_worker")

EXIT_CONFIG = 2


def run(worker: Worker, settings: Settings, stop: threading.Event) -> None:
    """`stop`이 설정될 때까지 작업을 처리한다. 쉬기는 `stop.wait`라 쉬는 중의 멈춤에 바로 깬다."""
    while not stop.is_set():
        try:
            processed = worker.process_one()
        except psycopg.OperationalError:
            # 접속 정보·메시지는 남기지 않는다(위험: 데이터노출)
            log.warning("db unavailable, retrying error=connection")
            processed = False
        except psycopg.Error as e:
            # 완료·실패 쓰기의 DB 오류. 작업은 임대가 끝나면 다시 가져간다
            log.warning("db error, retrying error=%s", type(e).__name__)
            processed = False
        except Exception as e:
            # 그 밖의 예상하지 못한 오류도 프로세스를 죽이지 않는다. 형 이름만 남긴다(메시지에 글이 실릴 수 있다)
            log.error("unexpected error, retrying error=%s", type(e).__name__)
            processed = False
        if not processed:
            stop.wait(settings.idle_sleep_seconds)


def main() -> int:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s %(message)s")
    try:
        settings = Settings.from_env()
    except ConfigError as e:
        print(f"설정 오류: {e.args[0]}", file=sys.stderr)
        return EXIT_CONFIG
    if not settings.embedding_enabled:
        # 임베딩 작업은 queued로 남는다. 키 값은 남기지 않는다
        log.warning("embedding disabled reason=no_key")

    stop = threading.Event()

    def request_stop(signum, frame) -> None:
        stop.set()

    signal.signal(signal.SIGTERM, request_stop)
    signal.signal(signal.SIGINT, request_stop)

    queue = JobQueue(settings.conninfo, settings)
    try:
        run(Worker(settings, queue), settings, stop)
    finally:
        queue.close()
    log.info("worker stopped")
    return 0


if __name__ == "__main__":
    sys.exit(main())
