"""워커를 실제 자식 프로세스(`python -m chaekmeokja_worker`)로 띄우는 도우미. 준비 고치기 자리.

- 작업 디렉터리는 `worker/`, 설정은 환경 변수로만 넘긴다. 부모 환경은 물려주지 않는다(개발자의 `.env` 값이
  섞여 "변수 없음" 시험이 흐려지지 않게). 실행에 필요한 `PATH`·`HOME`과 `support`를 찾을 `PYTHONPATH`만 더한다.
- 출력은 파일로 받는다(오래 도는 프로세스가 파이프 버퍼에 막히지 않게).
"""

from __future__ import annotations

import os
import subprocess
import sys
import time
from collections.abc import Callable, Mapping
from dataclasses import dataclass
from pathlib import Path

TESTS_ROOT = Path(__file__).resolve().parents[1]
WORKER_ROOT = TESTS_ROOT.parent


def child_env(env: Mapping[str, str], extra: Mapping[str, str] | None = None) -> dict[str, str]:
    """`make_env(...)`의 설정 변수에 실행에 필요한 것만 더한다."""
    result = dict(env)
    for name in ("PATH", "HOME", "TMPDIR"):
        if name in os.environ:
            result[name] = os.environ[name]
    result["PYTHONPATH"] = str(TESTS_ROOT)
    result["PYTHONUNBUFFERED"] = "1"
    result["PYTHONIOENCODING"] = "utf-8"
    result.update(extra or {})
    return result


def run_worker(env: Mapping[str, str], timeout: float = 30) -> subprocess.CompletedProcess[str]:
    """끝날 때까지 돌린다(설정이 틀려 바로 끝나는 경우). 제한 시간을 넘기면 죽이고 TimeoutExpired."""
    return subprocess.run(
        [sys.executable, "-m", "chaekmeokja_worker"],
        cwd=WORKER_ROOT,
        env=dict(env),
        capture_output=True,
        text=True,
        encoding="utf-8",
        errors="replace",
        timeout=timeout,
    )


@dataclass
class RunningWorker:
    process: subprocess.Popen
    stdout_path: Path
    stderr_path: Path

    def output(self) -> str:
        """지금까지의 표준 출력과 표준 오류."""
        parts = [path.read_text(encoding="utf-8", errors="replace") for path in (self.stdout_path, self.stderr_path)]
        return "\n".join(parts)

    def stop(self) -> None:
        """남아 있으면 죽인다(테스트 정리)."""
        if self.process.poll() is None:
            self.process.kill()
        self.process.wait(timeout=10)


def start_worker(env: Mapping[str, str], log_dir: Path) -> RunningWorker:
    """띄우고 기다리지 않는다. 정리는 `stop()`."""
    log_dir.mkdir(parents=True, exist_ok=True)
    stdout_path = log_dir / "worker.stdout"
    stderr_path = log_dir / "worker.stderr"
    with open(stdout_path, "wb") as stdout, open(stderr_path, "wb") as stderr:
        process = subprocess.Popen(
            [sys.executable, "-m", "chaekmeokja_worker"],
            cwd=WORKER_ROOT,
            env=dict(env),
            stdout=stdout,
            stderr=stderr,
            start_new_session=True,
        )
    return RunningWorker(process=process, stdout_path=stdout_path, stderr_path=stderr_path)


def wait_until(condition: Callable[[], bool], timeout: float, interval: float = 0.05) -> bool:
    """`condition()`이 참이 될 때까지 기다린다. 제한 시간 안에 참이 되었는지."""
    deadline = time.monotonic() + timeout
    while True:
        if condition():
            return True
        if time.monotonic() >= deadline:
            return False
        time.sleep(interval)
