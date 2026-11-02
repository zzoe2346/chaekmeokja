#!/usr/bin/env python3
"""인수 테스트 "검토표" 검사 (ADR 0017).

사람은 테스트 코드 대신 acceptance/<기능>/REVIEW.md를 기능 문서와 나란히 놓고 검토한다.
그 검토가 믿을 만하려면 검토표와 코드가 기계적으로 맞아야 해서, 아래를 확인한다.

1. 기능 문서 "사용자 스토리와 완료 기준" 표의 기능 ID가 모두 대조표나 "앱 확인 대상"에 있다
2. 대조표 "테스트" 칸의 클래스가 그 기능 폴더에 실제로 있다
3. @DisplayName은 기능·정책 ID로 시작하고, 그 ID가 대조표에 있다
4. expectError(..., "CODE")와 jsonPath("$.code").isEqualTo|value("CODE")의 code가 conventions.md 에러 표에 있다

"테스트 메서드마다 단언이 하나 이상"은 바이트코드로 보는 편이 정확해서 ArchitectureRulesTest가 맡는다.

기능 폴더 이름은 기능 문서 이름에서 '-'를 뺀 것이다(Java 패키지에 '-'를 쓸 수 없다): session-capture → sessioncapture.

사용법: review-sheet-check.py [저장소 루트]   (기본: 현재 폴더)
실패는 "파일:줄: 내용"으로 출력하고 GitHub 주석(::error)도 남긴다. 하나라도 있으면 종료 코드 1.
"""

from __future__ import annotations

import os
import re
import sys
from pathlib import Path

ID = r"(?:P-)?[A-Z]+-\d+"
ID_RE = re.compile(rf"\b{ID}\b")
CLASS_RE = re.compile(r"\b[A-Z][A-Za-z0-9_]*\b")
DISPLAY_NAME_RE = re.compile(r'@DisplayName\(\s*"((?:[^"\\]|\\.)*)"')
EXPECT_ERROR_RE = re.compile(r'expectError\((?:[^;"]|"(?:[^"\\]|\\.)*")*?,\s*"([A-Za-z_]+)"\s*\)', re.S)
JSONPATH_CODE_RE = re.compile(r'jsonPath\(\s*"\$\.code"\s*\)\s*\.(?:isEqualTo|value)\(\s*"([A-Za-z_]+)"\s*\)', re.S)
ERROR_ROW_RE = re.compile(r"^\|\s*\d{3}\s*\|\s*`([A-Z_]+)`\s*\|", re.M)

ACCEPTANCE = Path("server/src/test/java/com/chaekmeokja/acceptance")
FEATURES = Path("docs/product/features")
WORK = Path("docs/work")
# 공통 지침이 docs/common으로 옮겨 가는 동안(ADR 0024) 두 곳 다 본다
CONVENTIONS = Path("docs/common/conventions.md")
OLD_CONVENTIONS = Path("docs/dev/api/conventions.md")


class Report:
    def __init__(self, root: Path):
        self.root = root
        self.errors: list[str] = []

    def error(self, path: Path, line: int, message: str) -> None:
        rel = path.relative_to(self.root) if path.is_absolute() else path
        self.errors.append(f"{rel}:{line}: {message}")
        if os.environ.get("GITHUB_ACTIONS"):
            print(f"::error file={rel},line={line}::{message}")


def section(text: str, heading: str) -> tuple[str, int]:
    """'## heading'부터 다음 '## '까지의 본문과 시작 줄 번호. 없으면 ('', 0)."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip() == f"## {heading}":
            body = []
            for rest in lines[i + 1:]:
                if rest.startswith("## "):
                    break
                body.append(rest)
            return "\n".join(body), i + 2
    return "", 0


def table_rows(body: str, first_line: int) -> list[tuple[int, dict[str, str]]]:
    """마크다운 표를 (줄 번호, {머리글: 칸}) 목록으로. 구분 줄(| --- |)은 건너뛴다."""
    rows: list[tuple[int, dict[str, str]]] = []
    header: list[str] | None = None
    for offset, line in enumerate(body.splitlines()):
        if not line.strip().startswith("|"):
            header = None if line.strip() == "" else header
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            header = cells
        elif all(re.fullmatch(r":?-+:?", c) for c in cells if c):
            continue
        else:
            rows.append((first_line + offset, dict(zip(header, cells))))
    return rows


def feature_ids(doc: Path) -> list[tuple[str, int]]:
    body, start = section(doc.read_text(encoding="utf-8"), "사용자 스토리와 완료 기준")
    ids = []
    for line_no, row in table_rows(body, start):
        first = next(iter(row.values()), "")
        if re.fullmatch(ID, first.strip("* ")):
            ids.append((first.strip("* "), line_no))
    return ids


def documented_error_codes(root: Path) -> set[str]:
    text = (root / (CONVENTIONS if (root / CONVENTIONS).exists() else OLD_CONVENTIONS)).read_text(encoding="utf-8")
    body, _ = section(text, "에러 코드")
    codes = set(ERROR_ROW_RE.findall(body))
    if "`500 INTERNAL`" in body:
        codes.add("INTERNAL")
    return codes


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def check_feature(root: Path, folder: Path, error_codes: set[str], report: Report) -> None:
    docs = {p.stem.replace("-", ""): p for p in (root / FEATURES).glob("*.md") if p.stem != "README"}
    # 기획이 작업 폴더로 옮겨 가는 동안(ADR 0024): docs/work/<날짜>-<기능>/spec.md도 기능 문서로 본다.
    # 같은 기능이 두 곳에 있으면 옛 기능 문서를 쓴다. 날짜가 늦은 폴더가 이긴다(정렬 뒤 덮어씀)
    for spec in sorted((root / WORK).glob("*/spec.md")):
        name = re.sub(r"^\d{4}-\d{2}-\d{2}-", "", spec.parent.name).replace("-", "")
        if (root / FEATURES / f"{spec.parent.name[11:]}.md").exists():
            continue
        docs[name] = spec
    doc = docs.get(folder.name)
    review = folder / "REVIEW.md"
    if doc is None:
        report.error(folder, 1, f"'{folder.name}'에 맞는 기능 문서가 없다(docs/product/features/<이름>.md에서 '-'를 뺀 이름이어야 한다)")
        return
    if not review.exists():
        report.error(folder, 1, "REVIEW.md(검토표)가 없다")
        return

    text = review.read_text(encoding="utf-8")
    matrix_body, matrix_start = section(text, "대조표")
    app_body, app_start = section(text, "앱 확인 대상")
    if not matrix_start:
        report.error(review, 1, "'## 대조표'가 없다")
        return

    matrix = table_rows(matrix_body, matrix_start)
    matrix_ids: set[str] = set()
    for line_no, row in matrix:
        found = ID_RE.findall(row.get("ID", ""))
        if not found:
            report.error(review, line_no, "대조표 줄에 ID가 없다")
        matrix_ids.update(found)

    app_ids: set[str] = set()
    for _, row in table_rows(app_body, app_start):
        app_ids.update(ID_RE.findall(row.get("ID", "")))

    # 1. 기능 ID가 빠짐없이. 문서에서 ID를 하나도 못 읽었으면(제목·표 모양이 바뀜) 검사가 저절로 통과하지 않게 실패한다
    ids = feature_ids(doc)
    if not ids:
        report.error(doc, 1, "'## 사용자 스토리와 완료 기준' 표에서 기능 ID를 하나도 읽지 못했다(제목이나 첫 칸 모양이 바뀌었는지 본다)")
    for fid, line_no in ids:
        if fid not in matrix_ids and fid not in app_ids:
            report.error(doc, line_no, f"{fid}: {review.relative_to(root)}의 대조표에도 '앱 확인 대상'에도 없다")

    # 2. 대조표의 테스트 클래스가 실제로
    sources = {p.stem: p for p in folder.rglob("*.java")}
    for line_no, row in matrix:
        cell = row.get("테스트", "")
        names = CLASS_RE.findall(cell.replace("`", ""))
        if not names:
            report.error(review, line_no, "대조표 '테스트' 칸이 비어 있다")
        for name in names:
            if name not in sources:
                report.error(review, line_no, f"테스트 클래스 {name}: {folder.relative_to(root)}에 없다")

    # 3, 4. 테스트 코드
    for path in sorted(sources.values()):
        code = path.read_text(encoding="utf-8")
        for m in DISPLAY_NAME_RE.finditer(code):
            name = m.group(1)
            lead = re.match(rf"\s*({ID})\b", name)
            if not lead:
                report.error(path, line_of(code, m.start()), f'@DisplayName이 기능·정책 ID로 시작하지 않는다: "{name}"')
            elif lead.group(1) not in matrix_ids:
                report.error(path, line_of(code, m.start()), f"@DisplayName의 ID {lead.group(1)}: 대조표에 없다")
        for regex in (EXPECT_ERROR_RE, JSONPATH_CODE_RE):
            for m in regex.finditer(code):
                if m.group(1) not in error_codes:
                    report.error(path, line_of(code, m.start(1)), f"에러 code {m.group(1)}: conventions.md 에러 표에 없다")


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    report = Report(root)
    acceptance = root / ACCEPTANCE
    folders = sorted(p for p in acceptance.iterdir() if p.is_dir() and p.name != "support") if acceptance.exists() else []

    print("## 검토표")
    print()
    if not folders:
        print("검사할 기능 폴더(acceptance/<기능>/)가 아직 없어요.")
        return 0

    error_codes = documented_error_codes(root)
    for folder in folders:
        check_feature(root, folder, error_codes, report)

    if not report.errors:
        print("검토표와 코드가 맞아요: " + ", ".join(f"`{f.name}`" for f in folders))
        return 0
    print("검토표와 코드가 어긋나요. 인수 테스트는 잠겨 있으니 고치려면 `/spec-tests`로 다시 만들고 사람이 검토해요.")
    print()
    for e in report.errors:
        print(f"- `{e}`")
    return 1


if __name__ == "__main__":
    sys.exit(main())
