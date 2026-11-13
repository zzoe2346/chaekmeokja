"""환경 변수 → Settings. 이름과 기본값은 worker-foundation spec "설정" 표.

정책 값(임대, 재시도 간격, 최대 횟수, 제한 시간)은 코드에 박지 않고 여기서 읽는다.
값이 틀리면 ConfigError에 변수 이름만 담는다. 값(키, 비밀번호)은 메시지에 넣지 않는다.
"""

from __future__ import annotations

import os
from collections.abc import Mapping
from dataclasses import dataclass


class ConfigError(Exception):
    """설정이 없거나 틀림. args[0]은 변수 이름(들)만 담은 글이다."""


@dataclass(frozen=True)
class Settings:
    postgres_host: str
    postgres_port: int
    postgres_db: str
    postgres_user: str
    postgres_password: str
    s3_endpoint: str
    s3_access_key: str
    s3_secret_key: str
    s3_bucket: str
    s3_region: str
    voyage_api_key: str
    embed_endpoint: str
    embed_model: str
    embed_timeout_seconds: float
    job_lease_seconds: int
    analyze_timeout_seconds: float
    retry_delays_seconds: tuple[int, ...]
    max_attempts: int
    storage_timeout_seconds: float
    photo_max_bytes: int
    idle_sleep_seconds: float
    analyzer: str
    vision_fallback: bool  # 기기 OCR을 못 쓸 때 Vision(macOS)으로 대신할지(WRK-08)

    @property
    def embedding_enabled(self) -> bool:
        """Voyage 키가 있을 때만 임베딩한다. 없으면 `embed_highlight`를 가져가지 않고 남긴다(WRK-11)."""
        return bool(self.voyage_api_key)

    @property
    def conninfo(self) -> str:
        """psycopg 접속 정보. 로그에 남기지 않는다(비밀번호가 들어 있다)."""
        from psycopg.conninfo import make_conninfo

        return make_conninfo(
            host=self.postgres_host,
            port=self.postgres_port,
            dbname=self.postgres_db,
            user=self.postgres_user,
            password=self.postgres_password,
        )

    def retry_delay(self, attempts: int) -> int:
        """attempts번째 시도가 실패했을 때 다시 기다릴 초. attempts는 1부터."""
        return self.retry_delays_seconds[attempts - 1]

    @classmethod
    def from_env(cls, env: Mapping[str, str] | None = None) -> Settings:
        env = os.environ if env is None else env
        r = _Reader(env)
        settings = cls(
            postgres_host=r.text("POSTGRES_HOST", "localhost"),
            postgres_port=r.integer("POSTGRES_PORT", 5432),
            postgres_db=r.text("POSTGRES_DB"),
            postgres_user=r.text("POSTGRES_USER"),
            postgres_password=r.text("POSTGRES_PASSWORD"),
            s3_endpoint=r.text("S3_ENDPOINT", "http://localhost:8333"),
            s3_access_key=r.text("S3_ACCESS_KEY"),
            s3_secret_key=r.text("S3_SECRET_KEY"),
            s3_bucket=r.text("S3_BUCKET"),
            s3_region=r.text("S3_REGION", "us-east-1"),
            voyage_api_key=r.text("VOYAGE_API_KEY", ""),
            embed_endpoint=r.text("WORKER_EMBED_ENDPOINT", "https://api.voyageai.com/v1/embeddings"),
            embed_model=r.text("WORKER_EMBED_MODEL", "voyage-4-lite"),
            embed_timeout_seconds=r.number("WORKER_EMBED_TIMEOUT_SECONDS", 10),
            job_lease_seconds=r.integer("WORKER_JOB_LEASE_SECONDS", 60),
            analyze_timeout_seconds=r.number("WORKER_ANALYZE_TIMEOUT_SECONDS", 50),
            retry_delays_seconds=r.integers("WORKER_RETRY_DELAYS_SECONDS", (30, 120, 600)),
            max_attempts=r.integer("WORKER_MAX_ATTEMPTS", 4),
            storage_timeout_seconds=r.number("WORKER_STORAGE_TIMEOUT_SECONDS", 5),
            photo_max_bytes=r.integer("WORKER_PHOTO_MAX_BYTES", 8388608),
            idle_sleep_seconds=r.number("WORKER_IDLE_SLEEP_SECONDS", 1),
            analyzer=r.text("WORKER_ANALYZER", "chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer"),
            vision_fallback=r.boolean("WORKER_VISION_FALLBACK", True),
        )
        if r.errors:
            raise ConfigError(", ".join(r.errors))
        settings._check()
        return settings

    def _check(self) -> None:
        errors = []
        if self.max_attempts < 1:
            errors.append("WORKER_MAX_ATTEMPTS")
        if len(self.retry_delays_seconds) != self.max_attempts - 1:
            errors.append("WORKER_RETRY_DELAYS_SECONDS")
        if any(delay < 0 for delay in self.retry_delays_seconds):
            errors.append("WORKER_RETRY_DELAYS_SECONDS")
        if self.job_lease_seconds <= 0:
            errors.append("WORKER_JOB_LEASE_SECONDS")
        for name, value in (
            ("WORKER_ANALYZE_TIMEOUT_SECONDS", self.analyze_timeout_seconds),
            ("WORKER_EMBED_TIMEOUT_SECONDS", self.embed_timeout_seconds),
            ("WORKER_STORAGE_TIMEOUT_SECONDS", self.storage_timeout_seconds),
            ("WORKER_IDLE_SLEEP_SECONDS", self.idle_sleep_seconds),
            ("WORKER_PHOTO_MAX_BYTES", self.photo_max_bytes),
        ):
            if value <= 0:
                errors.append(name)
        if self.analyze_timeout_seconds >= self.job_lease_seconds:
            errors.append("WORKER_ANALYZE_TIMEOUT_SECONDS")
        if self.embed_timeout_seconds >= self.job_lease_seconds:
            errors.append("WORKER_EMBED_TIMEOUT_SECONDS")
        if errors:
            raise ConfigError(", ".join(errors))


class _Reader:
    """환경 변수를 읽으며 틀린 이름을 모은다. 틀린 값은 어디에도 남기지 않는다."""

    _MISSING = object()

    def __init__(self, env: Mapping[str, str]):
        self.env = env
        self.errors: list[str] = []

    def _raw(self, name: str, default):
        value = self.env.get(name)
        if value is None or value.strip() == "":
            if default is self._MISSING:
                self.errors.append(name)
            return default
        return value.strip()

    def text(self, name: str, default=_MISSING) -> str:
        value = self._raw(name, default)
        return "" if value is self._MISSING else value

    def integer(self, name: str, default=_MISSING) -> int:
        value = self._raw(name, default)
        if value is self._MISSING:
            return 0
        if isinstance(value, int):
            return value
        try:
            return int(value)
        except ValueError:
            self.errors.append(name)
            return 0

    def number(self, name: str, default=_MISSING) -> float:
        value = self._raw(name, default)
        if value is self._MISSING:
            return 0.0
        if isinstance(value, int | float):
            return float(value)
        try:
            result = float(value)
        except ValueError:
            self.errors.append(name)
            return 0.0
        if result != result or result in (float("inf"), float("-inf")) or result < 0:
            self.errors.append(name)
            return 0.0
        return result

    def boolean(self, name: str, default: bool) -> bool:
        value = self._raw(name, default)
        if isinstance(value, bool):
            return value
        if value.lower() in ("true", "false"):
            return value.lower() == "true"
        self.errors.append(name)
        return default

    def integers(self, name: str, default: tuple[int, ...]) -> tuple[int, ...]:
        value = self._raw(name, default)
        if isinstance(value, tuple):
            return value
        try:
            return tuple(int(part) for part in value.split(","))
        except ValueError:
            self.errors.append(name)
            return ()
