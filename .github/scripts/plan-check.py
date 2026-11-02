#!/usr/bin/env python3
"""plan.md 증명 검사 (ADR 0024, WF-06). review-sheet-check.py(ADR 0017)를 대체한다.

사람은 테스트 코드 대신 작업 폴더 plan.md의 증명 표를 승인한다. 그 승인이 믿을 만하려면
증명 표와 spec, 인수 테스트 코드가 기계적으로 맞아야 해서 아래를 확인한다.

1. 증명 표가 있는 plan.md는, 그 폴더 spec.md가 "새로"·"바꿈"으로 선언한 기능 ID를 증명 표나 "앱 확인 대상"에 모두 둔다.
   정책 ID(P-)는 다른 기능의 테스트가 확인하기도 해서(예: settings가 정한 P-DATA-02를 library가 확인) 여기서는 요구하지 않는다
2. 증명 표 "테스트" 칸의 클래스가 acceptance/ 아래에 실제로 있다.
   다만 그 plan의 클래스가 하나도 없으면 아직 빌드 전(plan 층)이라 건너뛴다. tests 층이 하나라도 더하면 전부 있어야 한다
3. 인수 테스트의 @DisplayName은 기능·정책 ID로 시작하고, 그 ID가 어느 plan.md 증명 표에 있다.
   빌드된 증명 줄은 그 ID로 시작하는 @DisplayName이 지정 클래스 안에 하나 이상 있다(표를 옮기지 않은 테스트를 막는다).
   인수 테스트 클래스(support/ 밖의 *Test.java)는 모두 어느 증명 표의 "테스트" 칸에 있다(표 밖의 테스트를 막는다)
4. expectError(..., "CODE")와 jsonPath("$.code").isEqualTo|value("CODE")의 code가 conventions.md 에러 표에 있다

증명 표: 머리글에 "ID"와 "테스트"가 있는 표. 앱 확인 대상: 제목에 "앱 확인"이 들어간 절의 표.
증명 표가 하나도 없는 plan.md(아직 계획 전)는 건너뛴다. 계획 없이 코드가 들어가는 것은 plan-first가 막는다.

"테스트 메서드마다 단언이 하나 이상"은 바이트코드로 보는 편이 정확해서 ArchitectureRulesTest가 맡는다.

사용법: plan-check.py [저장소 루트]   (기본: 현재 폴더)
실패는 "파일:줄: 내용"으로 출력하고 GitHub 주석(::error)도 남긴다. 하나라도 있으면 종료 코드 1.
"""

from __future__ import annotations

import importlib.util
import os
import re
import sys
from pathlib import Path

ID = r"(?:P-)?[A-Z]+-\d+"
ID_RE = re.compile(rf"\b{ID}\b")
CLASS_RE = re.compile(r"\b[A-Z][A-Za-z0-9_]*Test\b")
DISPLAY_NAME_RE = re.compile(r'@DisplayName\(\s*"((?:[^"\\]|\\.)*)"')
EXPECT_ERROR_RE = re.compile(r'expectError\((?:[^;"]|"(?:[^"\\]|\\.)*")*?,\s*"([A-Za-z_]+)"\s*\)', re.S)
JSONPATH_CODE_RE = re.compile(r'jsonPath\(\s*"\$\.code"\s*\)\s*\.(?:isEqualTo|value)\(\s*"([A-Za-z_]+)"\s*\)', re.S)
ERROR_ROW_RE = re.compile(r"^\|\s*\d{3}\s*\|\s*`([A-Z_]+)`\s*\|", re.M)
HEADING_RE = re.compile(r"^(#+)\s+(.*)$")

ACCEPTANCE = Path("server/src/test/java/com/chaekmeokja/acceptance")
WORK = Path("docs/work")
CONVENTIONS = Path("docs/common/conventions.md")

_spec = importlib.util.spec_from_file_location("work_index", Path(__file__).with_name("work-index.py"))
work_index = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(work_index)


class Report:
    def __init__(self, root: Path):
        self.root = root
        self.errors: list[str] = []

    def error(self, path: Path, line: int, message: str) -> None:
        rel = path.relative_to(self.root) if path.is_absolute() else path
        self.errors.append(f"{rel}:{line}: {message}")
        if os.environ.get("GITHUB_ACTIONS"):
            print(f"::error file={rel},line={line}::{message}")


def tables(text: str) -> list[tuple[str, list[tuple[int, dict[str, str]]]]]:
    """(가장 가까운 제목, [(줄 번호, {머리글: 칸})]) 목록. 구분 줄(| --- |)은 건너뛴다."""
    out: list[tuple[str, list[tuple[int, dict[str, str]]]]] = []
    heading, header, rows = "", None, None
    for no, line in enumerate(text.splitlines(), start=1):
        h = HEADING_RE.match(line)
        if h:
            heading = h.group(2)
        if not line.strip().startswith("|"):
            if header is not None:
                out.append((table_heading, rows))
            header, rows = None, None
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            header, rows, table_heading = cells, [], heading
        elif all(re.fullmatch(r":?-+:?", c) for c in cells if c):
            continue
        else:
            rows.append((no, dict(zip(header, cells))))
    if header is not None:
        out.append((table_heading, rows))
    return out


def documented_error_codes(root: Path) -> set[str]:
    text = (root / CONVENTIONS).read_text(encoding="utf-8")
    start = text.find("## 에러 코드")
    body = text[start:].split("\n## ", 1)[0] if start >= 0 else ""
    codes = set(ERROR_ROW_RE.findall(body))
    if "`500 INTERNAL`" in body:
        codes.add("INTERNAL")
    return codes


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def main() -> int:
    root = Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
    report = Report(root)
    print("## plan.md 증명")
    print()

    proof_ids: set[str] = set()
    referenced: set[str] = set()
    sources = {p.stem: p for p in (root / ACCEPTANCE).rglob("*.java")} if (root / ACCEPTANCE).exists() else {}
    checked: list[str] = []

    folders = sorted(p for p in (root / WORK).iterdir() if p.is_dir() and work_index.FOLDER_RE.match(p.name)) if (root / WORK).exists() else []
    for folder in folders:
        plan, spec = folder / "plan.md", folder / "spec.md"
        if not plan.exists() or not spec.exists():
            continue
        text = plan.read_text(encoding="utf-8")
        proof_rows, app_ids = [], set()
        for heading, rows in tables(text):
            if not rows:
                continue
            keys = rows[0][1].keys()
            if "앱 확인" in heading and "ID" in keys:
                for _, row in rows:
                    app_ids.update(ID_RE.findall(row.get("ID", "")))
            elif "ID" in keys and "테스트" in keys:
                proof_rows += rows
        if not proof_rows:
            continue

        planned = {n for _, row in proof_rows for n in CLASS_RE.findall(row.get("테스트", "").replace("`", ""))}
        built = any(n in sources for n in planned)
        checked.append(folder.name if built else f"{folder.name}(빌드 전)")
        ids_here: set[str] = set()
        for line_no, row in proof_rows:
            found = ID_RE.findall(row.get("ID", ""))
            if not found:
                report.error(plan, line_no, "증명 표 줄에 ID가 없다")
            ids_here.update(found)
            names = CLASS_RE.findall(row.get("테스트", "").replace("`", ""))
            if not names:
                report.error(plan, line_no, "증명 표 '테스트' 칸에 테스트 클래스가 없다")
            for name in names:
                if built and name not in sources:
                    report.error(plan, line_no, f"테스트 클래스 {name}: {ACCEPTANCE}에 없다")
            if built:
                leads = set()
                for name in names:
                    if name in sources:
                        code = sources[name].read_text(encoding="utf-8")
                        leads |= {m.group(1) for m in (re.match(rf"\s*({ID})\b", d) for d in DISPLAY_NAME_RE.findall(code)) if m}
                for fid in found:
                    if names and fid not in leads:
                        report.error(plan, line_no, f"{fid}: 지정한 테스트 클래스에 '{fid} …'로 시작하는 @DisplayName이 없다")
            referenced |= set(names)
        proof_ids |= ids_here

        decls = work_index.read_decls(spec)
        for fid in decls["새로"] + decls["바꿈"]:
            if fid.startswith("P-"):
                continue
            if fid not in ids_here and fid not in app_ids:
                report.error(plan, 1, f"{fid}: spec.md가 선언했지만 증명 표에도 '앱 확인 대상'에도 없다")

    error_codes = documented_error_codes(root)
    for path in sorted(sources.values()):
        if "/support/" in path.as_posix():
            continue
        if path.stem.endswith("Test") and path.stem not in referenced:
            report.error(path, 1, f"{path.stem}: 어느 plan.md 증명 표의 '테스트' 칸에도 없다")
        code = path.read_text(encoding="utf-8")
        for m in DISPLAY_NAME_RE.finditer(code):
            name = m.group(1)
            lead = re.match(rf"\s*({ID})\b", name)
            if not lead:
                report.error(path, line_of(code, m.start()), f'@DisplayName이 기능·정책 ID로 시작하지 않는다: "{name}"')
            elif lead.group(1) not in proof_ids:
                report.error(path, line_of(code, m.start()), f"@DisplayName의 ID {lead.group(1)}: 어느 plan.md 증명 표에도 없다")
        for regex in (EXPECT_ERROR_RE, JSONPATH_CODE_RE):
            for m in regex.finditer(code):
                if m.group(1) not in error_codes:
                    report.error(path, line_of(code, m.start(1)), f"에러 code {m.group(1)}: conventions.md 에러 표에 없다")

    if not report.errors:
        print("증명 표와 spec, 인수 테스트가 맞아요: " + (", ".join(f"`{c}`" for c in checked) or "증명 표가 있는 plan.md 없음"))
        return 0
    print("증명 표와 spec, 인수 테스트가 어긋나요. 머지된 인수 테스트는 잠겨 있으니, 표를 고치거나 새 작업 폴더로 바꿔요.")
    print()
    for e in report.errors:
        print(f"- `{e}`")
    return 1


if __name__ == "__main__":
    sys.exit(main())
