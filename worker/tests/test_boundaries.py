"""경계 검사(채점 파일). 워커는 정해진 표와 칸에만 쓴다(ADR 0012, spec V25).

`src/` 안 파이썬 파일의 문자열 상수(SQL)를 읽어, 쓰기 문(INSERT·UPDATE·DELETE·TRUNCATE)의 대상 표와
`highlights`에 쓰는 칸을 본다.
"""

from __future__ import annotations

import ast
import re
from pathlib import Path

import pytest

SRC = Path(__file__).resolve().parents[1] / "src"

ALLOWED_TABLES = {"processing_jobs", "page_images", "page_sentences", "highlights"}
ALLOWED_HIGHLIGHT_COLUMNS = {"embedding", "embedding_model", "embedded_text_version"}

# 쓰기가 아닌 UPDATE(`SELECT … FOR UPDATE`, `ON CONFLICT … DO UPDATE`)는 먼저 지운다
_NOT_WRITE = re.compile(r"\b(?:FOR\s+(?:NO\s+KEY\s+)?UPDATE|DO\s+UPDATE)\b", re.IGNORECASE)
_TABLE = r"(?:ONLY\s+)?([A-Za-z_][A-Za-z0-9_.]*)"
_ALIAS = r"(?:\s+(?:AS\s+)?(?!SET\b)[A-Za-z_]\w*)?"
# 글월 속 낱말(“update the job”)과 헷갈리지 않게 SQL 모양까지 본다
_WRITES = (
    re.compile(r"\bINSERT\s+INTO\s+" + _TABLE + r"\s*(?:\(|VALUES\b|SELECT\b|DEFAULT\b)", re.IGNORECASE),
    re.compile(r"\bUPDATE\s+" + _TABLE + _ALIAS + r"\s+SET\b", re.IGNORECASE),
    re.compile(r"\bDELETE\s+FROM\s+" + _TABLE, re.IGNORECASE),
    re.compile(r"\bTRUNCATE\s+(?:TABLE\s+)?" + _TABLE, re.IGNORECASE),
)
_HIGHLIGHT_SET = re.compile(
    r"\bUPDATE\s+(?:ONLY\s+)?(?:public\.)?highlights\b" + _ALIAS + r"\s+SET\s+(.*?)"
    r"(?=\bWHERE\b|\bFROM\b|\bRETURNING\b|;|$)",
    re.IGNORECASE | re.DOTALL,
)
_ASSIGNED = re.compile(r"(?:^|,)\s*(?:\w+\.)?(\w+)\s*=", re.DOTALL)


def written_tables(sql: str) -> set[str]:
    """SQL 글 하나가 쓰는(INSERT·UPDATE·DELETE·TRUNCATE) 표."""
    text = _NOT_WRITE.sub(" ", sql)
    return {m.group(1).lower().removeprefix("public.") for pattern in _WRITES for m in pattern.finditer(text)}


def sql_violations(sql: str) -> list[str]:
    """SQL 글 하나에서 경계를 어긴 쓰기를 찾는다."""
    found = [f"쓰면 안 되는 표: {table}" for table in sorted(written_tables(sql) - ALLOWED_TABLES)]
    text = _NOT_WRITE.sub(" ", sql)
    if any(
        m.group(1).lower().removeprefix("public.") == "highlights"
        for pattern in (_WRITES[0], _WRITES[2], _WRITES[3])
        for m in pattern.finditer(text)
    ):
        found.append("highlights에 행을 넣거나 지움")
    for match in _HIGHLIGHT_SET.finditer(text):
        for column in _ASSIGNED.findall(match.group(1)):
            if column.lower() not in ALLOWED_HIGHLIGHT_COLUMNS:
                found.append(f"highlights에 쓰면 안 되는 칸: {column}")
    return found


def string_constants(source: str) -> list[str]:
    """파이썬 소스의 문자열 상수(독스트링 빼고). f-string은 끼운 값을 자리표시로 바꿔 잇는다."""
    tree = ast.parse(source)
    docstrings = {
        id(node.body[0].value)
        for node in ast.walk(tree)
        if isinstance(node, ast.Module | ast.ClassDef | ast.FunctionDef | ast.AsyncFunctionDef)
        and node.body
        and isinstance(node.body[0], ast.Expr)
        and isinstance(node.body[0].value, ast.Constant)
    }
    strings = []
    for node in ast.walk(tree):
        if id(node) in docstrings:
            continue
        if isinstance(node, ast.JoinedStr):
            strings.append("".join(part.value if isinstance(part, ast.Constant) else " _ " for part in node.values))
        elif isinstance(node, ast.Constant) and isinstance(node.value, str):
            strings.append(node.value)
    return strings


def source_sql() -> list[tuple[Path, str]]:
    return [
        (path, text)
        for path in sorted(SRC.rglob("*.py"))
        for text in string_constants(path.read_text(encoding="utf-8"))
    ]


@pytest.mark.display("ADR 0012 V25 워커 SQL은 정해진 표와 highlights 임베딩 칸에만 쓴다")
def test_worker_writes_only_allowed_tables_and_columns():
    strings = source_sql()
    violations = [f"{path.relative_to(SRC)}: {v}" for path, text in strings for v in sql_violations(text)]
    assert violations == []

    # 검사가 실제 SQL을 읽었는지: 가져가기는 processing_jobs에 쓴다
    tables = set().union(*(written_tables(text) for _, text in strings))
    assert "processing_jobs" in tables
    assert tables <= ALLOWED_TABLES

    # 대조: 시험용 문자열은 검사가 잡는다
    assert sql_violations("UPDATE reading_sessions SET status = 'done' WHERE id = %s") != []
    assert sql_violations("UPDATE highlights SET text = %s WHERE id = %s") != []
    assert sql_violations("UPDATE highlights SET embedding = %s::vector, text = %s WHERE id = %s") != []
    assert sql_violations("UPDATE highlights h SET edited_text = %s WHERE h.id = %s") != []
    assert sql_violations("INSERT INTO reading_sessions (status) VALUES (%s)") != []
    assert sql_violations("DELETE FROM highlights WHERE id = %s") != []
    # 대조: 허용된 쓰기와 잠그는 읽기는 잡지 않는다
    assert (
        sql_violations(
            "UPDATE highlights SET embedding = %s::vector, embedding_model = %s, embedded_text_version = %s "
            "WHERE id = %s AND text_version = %s AND deleted_at IS NULL"
        )
        == []
    )
    assert sql_violations("SELECT id FROM processing_jobs WHERE status = 'queued' FOR UPDATE SKIP LOCKED") == []
