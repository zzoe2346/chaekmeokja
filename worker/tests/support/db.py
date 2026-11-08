"""데이터 넣기·행 고치기·행 읽기. 워커 코드가 아니라 테스트가 직접 쓰는 SQL이다.

- 사용자 → 책 → 세션 → 사진 → 문장(`highlights`) 순으로 최소 행을 만든다.
- 시각은 DB `now()` 기준의 간격 글(`'-1 second'`, `'1 minute'`)로 넘긴다. 시계를 움직이지 않는다.
- `embed_highlight` 작업은 `ck_processing_jobs_target` 때문에 문장 행이 있어야 넣을 수 있다.
"""

from __future__ import annotations

import itertools
from dataclasses import dataclass
from datetime import datetime
from typing import Any

import psycopg
from psycopg.rows import dict_row

_seq = itertools.count(1)


def _next() -> int:
    return next(_seq)


@dataclass(frozen=True)
class Session:
    user_id: int
    book_id: int
    session_id: int


def insert_session(conn: psycopg.Connection) -> Session:
    """사용자·책·세션 하나씩."""
    n = _next()
    user_id = conn.execute(
        "INSERT INTO users (public_id, created_at, updated_at) VALUES (%s, now(), now()) RETURNING id",
        (f"us_test{n}",),
    ).fetchone()[0]
    book_id = conn.execute(
        """
        INSERT INTO books (public_id, user_id, title, title_key, author_key, status, created_at, updated_at)
        VALUES (%s, %s, %s, %s, '', 'reading', now(), now()) RETURNING id
        """,
        (f"bk_test{n}", user_id, f"책 {n}", f"책 {n}"),
    ).fetchone()[0]
    session_id = conn.execute(
        """
        INSERT INTO reading_sessions (public_id, user_id, book_id, status, started_at, created_at, updated_at)
        VALUES (%s, %s, %s, 'open', now(), now(), now()) RETURNING id
        """,
        (f"se_test{n}", user_id, book_id),
    ).fetchone()[0]
    return Session(user_id=user_id, book_id=book_id, session_id=session_id)


def insert_photo(
    conn: psycopg.Connection,
    session: Session | None = None,
    *,
    status: str = "queued",
    storage_key: str | None = None,
) -> int:
    """사진 한 장. 세션을 주지 않으면 새로 만든다. 사진 id를 돌려준다."""
    session = session or insert_session(conn)
    n = _next()
    return conn.execute(
        """
        INSERT INTO page_images (public_id, user_id, session_id, shot_order, status, storage_key,
                                 content_type, byte_size, idempotency_key, request_hash,
                                 created_at, updated_at)
        VALUES (%s, %s, %s, %s, %s, %s, 'image/jpeg', 1000, %s, %s, now(), now())
        RETURNING id
        """,
        (
            f"ph_test{n}",
            session.user_id,
            session.session_id,
            n,
            status,
            storage_key or f"photos/test/{n}.jpg",
            f"key-{n}",
            f"hash-{n}",
        ),
    ).fetchone()[0]


def insert_highlight(
    conn: psycopg.Connection,
    *,
    text: str = "문장",
    edited_text: str | None = None,
    text_version: int = 1,
    deleted: bool = False,
    photo_status: str = "ready",
) -> int:
    """내 문장 하나(그 사진과 세션도 함께). 문장 id를 돌려준다."""
    session = insert_session(conn)
    image_id = insert_photo(conn, session, status=photo_status)
    n = _next()
    return conn.execute(
        """
        INSERT INTO highlights (public_id, user_id, session_id, image_id, book_id, sentence_count, text,
                                edited_text, mark_type, detected_by, review_status, text_version,
                                deleted_at, created_at, updated_at)
        VALUES (%s, %s, %s, %s, %s, 1, %s, %s, 'manual', 'user', 'confirmed', %s,
                CASE WHEN %s THEN now() END, now(), now())
        RETURNING id
        """,
        (
            f"hl_test{n}",
            session.user_id,
            session.session_id,
            image_id,
            session.book_id,
            text,
            edited_text,
            text_version,
            deleted,
        ),
    ).fetchone()[0]


def insert_analyze_job(
    conn: psycopg.Connection,
    image_id: int,
    *,
    status: str = "queued",
    attempts: int = 0,
    run_after: str = "-1 second",
    locked_until: str | None = None,
    last_error: str | None = None,
) -> int:
    """`analyze_photo` 작업. `run_after`·`locked_until`은 now()에 더할 간격 글."""
    return conn.execute(
        """
        INSERT INTO processing_jobs (job_type, image_id, status, attempts, run_after, locked_until,
                                     last_error, created_at, updated_at)
        VALUES ('analyze_photo', %s, %s, %s, now() + %s::interval,
                now() + %s::interval, %s, now(), now())
        RETURNING id
        """,
        (image_id, status, attempts, run_after, locked_until, last_error),
    ).fetchone()[0]


def insert_embed_job(
    conn: psycopg.Connection,
    highlight_id: int,
    *,
    status: str = "queued",
    attempts: int = 0,
    run_after: str = "-1 second",
    locked_until: str | None = None,
) -> int:
    """`embed_highlight` 작업."""
    return conn.execute(
        """
        INSERT INTO processing_jobs (job_type, highlight_id, status, attempts, run_after, locked_until,
                                     created_at, updated_at)
        VALUES ('embed_highlight', %s, %s, %s, now() + %s::interval, now() + %s::interval, now(), now())
        RETURNING id
        """,
        (highlight_id, status, attempts, run_after, locked_until),
    ).fetchone()[0]


def queued_photo_job(conn: psycopg.Connection, *, run_after: str = "-1 second") -> tuple[int, int]:
    """`queued` 사진과 그 `queued` 분석 작업. (작업 id, 사진 id)."""
    image_id = insert_photo(conn, status="queued")
    return insert_analyze_job(conn, image_id, run_after=run_after), image_id


def processing_photo_job(
    conn: psycopg.Connection, *, attempts: int, locked_until: str, run_after: str = "-2 minutes"
) -> tuple[int, int]:
    """처리 중인 사진과 그 분석 작업(임대 중이거나 끝남). (작업 id, 사진 id)."""
    image_id = insert_photo(conn, status="processing")
    job_id = insert_analyze_job(
        conn, image_id, status="processing", attempts=attempts, run_after=run_after, locked_until=locked_until
    )
    return job_id, image_id


def set_job_times(
    conn: psycopg.Connection, job_id: int, *, run_after: str | None = None, locked_until: str | None = None
) -> None:
    """ "시간이 지난" 상황을 만든다: 칸을 now() + 간격으로 고친다."""
    if run_after is not None:
        conn.execute("UPDATE processing_jobs SET run_after = now() + %s::interval WHERE id = %s", (run_after, job_id))
    if locked_until is not None:
        conn.execute(
            "UPDATE processing_jobs SET locked_until = now() + %s::interval WHERE id = %s", (locked_until, job_id)
        )


def copy_run_after(conn: psycopg.Connection, from_job_id: int, to_job_id: int) -> None:
    """두 작업의 `run_after`를 똑같이 맞춘다."""
    conn.execute(
        "UPDATE processing_jobs SET run_after = (SELECT run_after FROM processing_jobs WHERE id = %s) WHERE id = %s",
        (from_job_id, to_job_id),
    )


def reset_to_queued(conn: psycopg.Connection, job_id: int, image_id: int) -> None:
    """작업과 사진을 처음 넣은 상태로 되돌린다(같은 작업으로 여러 번 시험할 때)."""
    conn.execute(
        """
        UPDATE processing_jobs
        SET status = 'queued', attempts = 0, run_after = now() - interval '1 second', locked_until = NULL,
            last_error = NULL
        WHERE id = %s
        """,
        (job_id,),
    )
    conn.execute("UPDATE page_images SET status = 'queued' WHERE id = %s", (image_id,))


def job_row(conn: psycopg.Connection, job_id: int) -> dict[str, Any]:
    with conn.cursor(row_factory=dict_row) as cur:
        row = cur.execute("SELECT * FROM processing_jobs WHERE id = %s", (job_id,)).fetchone()
    assert row is not None, f"작업 {job_id} 행이 없다"
    return row


def photo_row(conn: psycopg.Connection, image_id: int) -> dict[str, Any]:
    with conn.cursor(row_factory=dict_row) as cur:
        row = cur.execute("SELECT * FROM page_images WHERE id = %s", (image_id,)).fetchone()
    assert row is not None, f"사진 {image_id} 행이 없다"
    return row


def all_rows(conn: psycopg.Connection, table: str) -> list[dict[str, Any]]:
    """표 전체를 id 순으로(행이 그대로인지 비교할 때)."""
    with conn.cursor(row_factory=dict_row) as cur:
        return cur.execute(f"SELECT * FROM {table} ORDER BY id").fetchall()


def seconds_from_now(conn: psycopg.Connection, at: datetime) -> float:
    """DB now() 기준으로 `at`이 몇 초 뒤인가(지났으면 음수)."""
    return conn.execute("SELECT extract(epoch FROM (%s::timestamptz - now()))::float8", (at,)).fetchone()[0]


def insert_page_sentences(conn: psycopg.Connection, image_id: int, texts: list[str]) -> None:
    """그 사진의 페이지 문장(`idx`는 0부터 순서대로)."""
    for idx, text in enumerate(texts):
        conn.execute(
            "INSERT INTO page_sentences (image_id, idx, raw_text, created_at) VALUES (%s, %s, %s, now())",
            (image_id, idx, text),
        )


def page_sentence_rows(conn: psycopg.Connection, image_id: int) -> list[dict[str, Any]]:
    """그 사진의 페이지 문장을 `idx` 순으로."""
    with conn.cursor(row_factory=dict_row) as cur:
        return cur.execute("SELECT * FROM page_sentences WHERE image_id = %s ORDER BY idx", (image_id,)).fetchall()


def restart_ids(conn: psycopg.Connection, table: str, start: int) -> None:
    """그 표의 다음 id를 `start`로. 로그에 id가 있는지 숫자로 찾을 때 흔한 숫자(1, 2)와 겹치지 않게."""
    conn.execute(f"ALTER TABLE {table} ALTER COLUMN id RESTART WITH {int(start)}")


# --- 단위 4(임베딩) 도우미 ---


def _parse_vector(text: str | None) -> list[float] | None:
    """pgvector 글 모양(`[0.1,0.2,…]`)을 숫자 목록으로."""
    if text is None:
        return None
    return [float(part) for part in text.strip("[]").split(",")]


def highlight_row(conn: psycopg.Connection, highlight_id: int) -> dict[str, Any]:
    """문장 행. `embedding`은 `embedding::text`를 읽어 숫자 목록(없으면 None)으로 바꾼 값."""
    with conn.cursor(row_factory=dict_row) as cur:
        row = cur.execute(
            """
            SELECT id, text, edited_text, text_version, deleted_at, embedding::text AS embedding,
                   embedding_model, embedded_text_version
            FROM highlights WHERE id = %s
            """,
            (highlight_id,),
        ).fetchone()
    assert row is not None, f"문장 {highlight_id} 행이 없다"
    row["embedding"] = _parse_vector(row["embedding"])
    return row


def edit_highlight(conn: psycopg.Connection, highlight_id: int, edited_text: str) -> None:
    """서버의 문장 고치기 흉내: 보이는 글을 바꾸고 `text_version` + 1."""
    conn.execute(
        "UPDATE highlights SET edited_text = %s, text_version = text_version + 1, updated_at = now() WHERE id = %s",
        (edited_text, highlight_id),
    )


def delete_highlight(conn: psycopg.Connection, highlight_id: int) -> None:
    """서버의 문장 지우기 흉내: `deleted_at = now()`."""
    conn.execute("UPDATE highlights SET deleted_at = now(), updated_at = now() WHERE id = %s", (highlight_id,))


def embed_job_rows(conn: psycopg.Connection, highlight_id: int) -> list[dict[str, Any]]:
    """그 문장의 `embed_highlight` 작업을 id 순으로."""
    with conn.cursor(row_factory=dict_row) as cur:
        return cur.execute(
            "SELECT * FROM processing_jobs WHERE job_type = 'embed_highlight' AND highlight_id = %s ORDER BY id",
            (highlight_id,),
        ).fetchall()


# --- 단위 5(실행 반복) 도우미 ---


def other_client_count(conn: psycopg.Connection) -> int:
    """이 연결 말고 같은 DB에 붙은 클라이언트 수. 띄운 워커가 DB에 붙었는지(쉬는 중인지) 볼 때."""
    return conn.execute(
        """
        SELECT count(*) FROM pg_stat_activity
        WHERE datname = current_database() AND pid <> pg_backend_pid() AND backend_type = 'client backend'
        """
    ).fetchone()[0]
