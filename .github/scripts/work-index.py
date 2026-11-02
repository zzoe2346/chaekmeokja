#!/usr/bin/env python3
"""작업 폴더 기능 ID 색인 (ADR 0024, WF-05).

docs/work/<날짜>-<이름>/spec.md 머리의 선언을 날짜순으로 읽어 "기능 ID → 최신 폴더"를 만든다.

    새로: SET-01, SET-02, P-DATA-01      범위: SHARE-01~03, WF-01~WF-10도 된다
    바꿈: SET-01 (이전: 2026-10-30-settings)
    결번: LIB-02

실패하는 경우
1. 같은 ID를 두 폴더가 "새로" 선언한다
2. 아직 아무 폴더도 만들지 않은 ID를 "바꿈"으로 선언한다
3. 결번한 ID를 뒤 폴더가 다시 "새로"나 "바꿈"으로 쓴다
4. spec.md에 선언이 하나도 없다(_template은 빼고). intent만 있는 폴더(spec 층 전)는 건너뛴다
5. spec.md 표 첫 칸의 ID 모음과 선언(새로+바꿈+결번)이 다르다(표에 더하고 선언을 빠뜨린 것)

사용법: work-index.py [저장소 루트] [--id 기능ID]
  --id를 주면 그 ID의 최신 폴더만 출력한다(스킬과 에이전트가 쓴다).
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

WORK = Path("docs/work")
ID = r"(?:P-)?[A-Z]+-\d+"
DECL_RE = re.compile(r"^(새로|바꿈|결번):(.*)$", re.M)
RANGE_RE = re.compile(rf"({ID})\s*~\s*((?:P-)?[A-Z]+-)?(\d+)")
# 경계는 \b로 보지 않는다. 한글 조사(SET-04가, X-02는)도 낱말 글자라 \b가 경계로 보지 않아서다
ID_RE = re.compile(rf"(?<![A-Za-z0-9-]){ID}(?![0-9])")
FOLDER_RE = re.compile(r"^\d{4}-\d{2}-\d{2}-")
TABLE_ID_RE = re.compile(rf"^\|\s*\**({ID})\**\s*\|", re.M)


def expand(text: str) -> list[str]:
    """'SET-01, SHARE-01~03, WF-01~WF-10 (설명)' → ID 목록. 괄호 안은 읽지 않는다."""
    text = re.sub(r"\([^)]*\)", "", text)
    ids: list[str] = []
    for part in re.split(r"[,，]", text):
        m = RANGE_RE.search(part)
        if m:
            start = m.group(1)
            prefix, num = re.match(r"(.*-)(\d+)$", start).groups()
            end = int(m.group(3))
            width = len(num)
            ids += [f"{prefix}{n:0{width}d}" for n in range(int(num), end + 1)]
        else:
            ids += ID_RE.findall(part)
    return ids


def read_decls(spec: Path) -> dict[str, list[str]]:
    return read_decls_text(spec.read_text(encoding="utf-8"))


def read_decls_text(text: str) -> dict[str, list[str]]:
    head = text.split("\n## ", 1)[0]
    decls: dict[str, list[str]] = {"새로": [], "바꿈": [], "결번": []}
    for kind, rest in DECL_RE.findall(head):
        decls[kind] += expand(rest)
    return decls


def build(root: Path) -> tuple[dict[str, str], dict[str, str], list[str]]:
    latest: dict[str, str] = {}
    retired: dict[str, str] = {}
    errors: list[str] = []
    folders = sorted(p for p in (root / WORK).iterdir() if p.is_dir() and FOLDER_RE.match(p.name)) if (root / WORK).exists() else []
    for folder in folders:
        spec = folder / "spec.md"
        rel = spec.relative_to(root)
        if not spec.exists():
            continue
        d = read_decls(spec)
        if not any(d.values()):
            errors.append(f"{rel}: 머리에 '새로:', '바꿈:', '결번:' 선언이 없다")
            continue
        declared = set(d["새로"]) | set(d["바꿈"]) | set(d["결번"])
        in_tables = set(TABLE_ID_RE.findall(spec.read_text(encoding="utf-8")))
        if in_tables - declared:
            errors.append(f"{rel}: 표에는 있지만 선언에 없는 ID: {', '.join(sorted(in_tables - declared))}")
        if declared - in_tables:
            errors.append(f"{rel}: 선언했지만 요구사항 표에 없는 ID: {', '.join(sorted(declared - in_tables))}")
        for fid in d["새로"]:
            if fid in retired:
                errors.append(f"{rel}: {fid}는 {retired[fid]}에서 결번했다. 다시 쓰지 않는다")
            elif fid in latest:
                errors.append(f"{rel}: {fid}를 새로 선언했지만 이미 {latest[fid]}에 있다. '바꿈'으로 적는다")
            else:
                latest[fid] = folder.name
        for fid in d["바꿈"]:
            if fid in retired:
                errors.append(f"{rel}: {fid}는 {retired[fid]}에서 결번했다. 다시 쓰지 않는다")
            elif fid not in latest:
                errors.append(f"{rel}: {fid}를 바꿈으로 선언했지만 앞선 폴더에 없다. '새로'로 적는다")
            else:
                latest[fid] = folder.name
        for fid in d["결번"]:
            retired.setdefault(fid, folder.name)
            latest.pop(fid, None)
    return latest, retired, errors


def main() -> int:
    args = sys.argv[1:]
    want = None
    if "--id" in args:
        i = args.index("--id")
        want = args[i + 1]
        del args[i:i + 2]
    root = Path(args[0] if args else ".").resolve()
    latest, retired, errors = build(root)

    if want:
        if want in latest:
            print(f"docs/work/{latest[want]}/spec.md")
            return 0
        print(f"{want}: 없음" + (f" (결번: {retired[want]})" if want in retired else ""), file=sys.stderr)
        return 1

    print("## 작업 폴더 색인")
    print()
    if errors:
        for e in errors:
            print(f"- `{e}`")
            if os.environ.get("GITHUB_ACTIONS"):
                print(f"::error::{e}")
        return 1
    by_folder: dict[str, list[str]] = {}
    for fid, folder in latest.items():
        by_folder.setdefault(folder, []).append(fid)
    print(f"기능 ID {len(latest)}개, 결번 {len(retired)}개. 폴더마다 지금 최신인 ID:")
    print()
    for folder in sorted(by_folder):
        print(f"- `{folder}`: {', '.join(by_folder[folder])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
