"""워커 테스트 바탕(채점 파일). 실제 PostgreSQL·SeaweedFS 컨테이너, 스키마, 표 비우기, 표시 이름, 설정.

- DB: 서버와 같은 `pgvector/pgvector:pg16`을 세션마다 한 번 띄우고 서버 마이그레이션 `V*.sql`을
  버전 숫자 순으로 그대로 적용한다. 스키마의 기준은 서버 마이그레이션 하나다(spec "테스트").
- 저장소: compose와 같은 명령의 SeaweedFS. 그 픽스처를 쓰는 테스트에서만 뜬다.
- 시각은 DB `now()`로만 본다. 시계를 움직이지 않는다.
"""

from __future__ import annotations

import re
import warnings
from collections.abc import Callable, Iterator, Mapping
from dataclasses import dataclass
from pathlib import Path

import psycopg
import pytest
from psycopg.conninfo import make_conninfo
from testcontainers.community.postgres import PostgresContainer
from testcontainers.core.container import DockerContainer
from testcontainers.core.wait_strategies import HttpWaitStrategy

WORKER_ROOT = Path(__file__).resolve().parents[1]
MIGRATIONS = WORKER_ROOT.parent / "server" / "src" / "main" / "resources" / "db" / "migration"

POSTGRES_IMAGE = "pgvector/pgvector:pg16"
SEAWEEDFS_IMAGE = "chrislusf/seaweedfs:4.50"

S3_BUCKET = "chaekmeokja-photos"
S3_ACCESS_KEY = "chaekmeokja"
S3_SECRET_KEY = "chaekmeokja-secret"
S3_REGION = "us-east-1"
VOYAGE_API_KEY = "test-voyage-key"

# 워커가 쓰는 표와 그 위(참조하는) 행. CASCADE로 나머지 참조 행도 함께 비운다
TABLES_TO_CLEAR = (
    "processing_jobs",
    "page_sentences",
    "review_drafts",
    "highlights",
    "page_images",
    "reading_sessions",
    "books",
    "users",
)

# 이 픽스처를 쓰는 테스트만 표를 비운다
DB_FIXTURES = ("db", "db_conninfo", "make_settings")

_VERSION = re.compile(r"^V(\d+)__.+\.sql$")


@dataclass(frozen=True)
class Postgres:
    host: str
    port: int
    dbname: str
    user: str
    password: str

    @property
    def conninfo(self) -> str:
        return make_conninfo(host=self.host, port=self.port, dbname=self.dbname, user=self.user, password=self.password)


@dataclass(frozen=True)
class S3:
    endpoint: str
    bucket: str
    access_key: str
    secret_key: str
    region: str


def migration_files() -> list[Path]:
    """서버 마이그레이션을 버전 숫자 순으로(V10이 V2 뒤에)."""
    files = []
    for path in MIGRATIONS.glob("V*.sql"):
        match = _VERSION.match(path.name)
        if match:
            files.append((int(match.group(1)), path))
    files.sort()
    return [path for _, path in files]


@pytest.fixture(scope="session")
def postgres() -> Iterator[Postgres]:
    container = PostgresContainer(POSTGRES_IMAGE, driver=None)
    container.start()
    try:
        info = Postgres(
            host=container.get_container_host_ip(),
            port=int(container.get_exposed_port(5432)),
            dbname=container.dbname,
            user=container.username,
            password=container.password,
        )
        with psycopg.connect(info.conninfo, autocommit=True) as conn:
            for path in migration_files():
                conn.execute(path.read_text(encoding="utf-8"))
        yield info
    finally:
        container.stop()


@pytest.fixture
def db_conninfo(postgres: Postgres) -> str:
    """워커와 테스트가 같은 DB에 연결할 접속 문자열."""
    return postgres.conninfo


@pytest.fixture
def db(db_conninfo: str) -> Iterator[psycopg.Connection]:
    """테스트가 데이터를 넣고 읽는 연결(autocommit). 워커의 연결과 따로다."""
    with psycopg.connect(db_conninfo, autocommit=True) as conn:
        yield conn


@pytest.fixture(scope="session")
def seaweedfs() -> Iterator[S3]:
    """S3 호환 저장소. 이 픽스처를 쓰는 테스트가 있을 때만 뜬다."""
    container = (
        DockerContainer(SEAWEEDFS_IMAGE)
        .with_command(f"mini -dir=/data -bucket={S3_BUCKET}")
        .with_env("AWS_ACCESS_KEY_ID", S3_ACCESS_KEY)
        .with_env("AWS_SECRET_ACCESS_KEY", S3_SECRET_KEY)
        .with_exposed_ports(8333)
        .waiting_for(HttpWaitStrategy(8333, "/healthz").with_startup_timeout(120))
    )
    container.start()
    try:
        host = container.get_container_host_ip()
        port = container.get_exposed_port(8333)
        yield S3(
            endpoint=f"http://{host}:{port}",
            bucket=S3_BUCKET,
            access_key=S3_ACCESS_KEY,
            secret_key=S3_SECRET_KEY,
            region=S3_REGION,
        )
    finally:
        container.stop()


@pytest.fixture(autouse=True)
def _clear_tables(request: pytest.FixtureRequest) -> None:
    """DB를 쓰는 테스트마다 워커가 쓰는 표를 비운다. 행 수를 전제로 둘 수 있게."""
    if not any(name in request.fixturenames for name in DB_FIXTURES):
        return
    postgres: Postgres = request.getfixturevalue("postgres")
    with psycopg.connect(postgres.conninfo, autocommit=True) as conn:
        conn.execute(f"TRUNCATE {', '.join(TABLES_TO_CLEAR)} RESTART IDENTITY CASCADE")


@pytest.fixture(autouse=True)
def _display_name(request: pytest.FixtureRequest) -> None:
    """`@pytest.mark.display("…")`를 JUnit testcase 이름으로 쓴다(검사가 이 이름의 V 번호를 본다).

    `record_xml_attribute`는 xunit2에서도 이름을 바꾸지만 실험 기능·xunit2 경고를 내므로, 표시가 있는
    테스트에서만 부르고 그 경고만 끈다.
    """
    marker = request.node.get_closest_marker("display")
    if marker is None or not marker.args:
        return
    with warnings.catch_warnings():
        warnings.filterwarnings("ignore", message="record_xml_attribute")
        record: Callable[[str, str], None] = request.getfixturevalue("record_xml_attribute")
    record("name", str(marker.args[0]))


def base_env(postgres: Postgres) -> dict[str, str]:
    """워커 설정의 환경 변수. 저장소는 기본으로 닿지 않는 주소이고, 쓰는 테스트가 덮는다."""
    return {
        "POSTGRES_HOST": postgres.host,
        "POSTGRES_PORT": str(postgres.port),
        "POSTGRES_DB": postgres.dbname,
        "POSTGRES_USER": postgres.user,
        "POSTGRES_PASSWORD": postgres.password,
        "S3_ENDPOINT": "http://127.0.0.1:9",
        "S3_ACCESS_KEY": S3_ACCESS_KEY,
        "S3_SECRET_KEY": S3_SECRET_KEY,
        "S3_BUCKET": S3_BUCKET,
        "S3_REGION": S3_REGION,
        "VOYAGE_API_KEY": VOYAGE_API_KEY,
    }


@pytest.fixture
def make_env(postgres: Postgres) -> Callable[..., dict[str, str]]:
    """환경 변수 dict를 만든다. `overrides`의 값이 None이면 그 변수를 뺀다."""

    def build(overrides: Mapping[str, str | None] | None = None) -> dict[str, str]:
        env = base_env(postgres)
        for key, value in (overrides or {}).items():
            if value is None:
                env.pop(key, None)
            else:
                env[key] = value
        return env

    return build


@pytest.fixture
def make_settings(make_env: Callable[..., dict[str, str]]) -> Callable[..., object]:
    """`Settings.from_env(환경 변수 dict)`로 워커 설정을 만든다."""

    def build(overrides: Mapping[str, str | None] | None = None) -> object:
        from chaekmeokja_worker.config import Settings

        return Settings.from_env(make_env(overrides))

    return build
