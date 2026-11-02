#!/usr/bin/env python3
"""인수 테스트와 spec 선언 검사 (ADR 0024, WF-06). review-sheet-check.py(ADR 0017)를 대체한다.

사람은 plan.md의 증명(어떤 테스트가 어느 기능 ID의 무엇을 확인하나)을 플랜 모드에서 승인하고,
테스트 코드는 읽지 않는다. 그래서 기계는 plan의 모양이 아니라 spec 선언과 테스트 코드를 맞춘다.

1. 빌드가 시작된 작업(spec이 선언한 ID 가운데 하나라도 인수 테스트가 있음)은, 선언한 기능 ID(정책 P- 제외)마다
   그 ID로 시작하는 @DisplayName의 인수 테스트가 있다. plan.md에 "앱에서 확인"과 함께 적힌 ID(서버 테스트로 확인할 수 없음)는 뺀다
2. 인수 테스트의 @DisplayName은 기능·정책 ID로 시작하고, 그 ID는 어느 작업 폴더 spec이 선언한 최신 ID다
3. expectError(..., "CODE")와 jsonPath("$.code").isEqualTo|value("CODE")의 code가 conventions.md 에러 표에 있다

테스트가 증명의 뜻을 정확히 옮겼는지(경계값, 줄 단위 짝)는 기계로 볼 수 없어 spec-auditor가 맡는다.
"테스트 메서드마다 단언이 하나 이상"은 ArchitectureRulesTest가 맡는다.

사용법
  plan-check.py [저장소 루트]                  작업 트리를 검사한다(CI review-sheet 잡)
  plan-check.py --ready <git 참조> <폴더 이름>   그 참조(main)에 폴더의 plan.md(증명 절 있음)와
                                               선언한 ID의 인수 테스트가 모두 있는지 본다(plan-first가 부른다)
실패는 "파일:줄: 내용"으로 출력하고 GitHub 주석(::error)도 남긴다. 하나라도 있으면 종료 코드 1.
"""

from __future__ import annotations

import importlib.util
import os
import re
import subprocess
import sys
from pathlib import Path

ID = r"(?:P-)?[A-Z]+-\d+"
# 경계는 \b로 보지 않는다. 한글 조사(SET-04가, X-02는)도 낱말 글자라 \b가 경계로 보지 않아서다
ID_RE = re.compile(rf"(?<![A-Za-z0-9-]){ID}(?![0-9])")
LEAD_RE = re.compile(rf"\s*({ID})(?![0-9])")
DISPLAY_NAME_RE = re.compile(r'@DisplayName\(\s*"((?:[^"\\]|\\.)*)"')
EXPECT_ERROR_RE = re.compile(r'expectError\((?:[^;"]|"(?:[^"\\]|\\.)*")*?,\s*"([A-Za-z_]+)"\s*\)', re.S)
JSONPATH_CODE_RE = re.compile(r'jsonPath\(\s*"\$\.code"\s*\)\s*\.(?:isEqualTo|value)\(\s*"([A-Za-z_]+)"\s*\)', re.S)
ERROR_ROW_RE = re.compile(r"^\|\s*\d{3}\s*\|\s*`([A-Z_]+)`\s*\|", re.M)
PROOF_HEADING_RE = re.compile(r"^#+\s.*(증명|Proof)", re.M | re.I)
APP_RE = re.compile(r"앱(에서)?\s*확인")

ACCEPTANCE = Path("server/src/test/java/com/chaekmeokja/acceptance")
WORK = Path("docs/work")
CONVENTIONS = Path("docs/common/conventions.md")

_spec = importlib.util.spec_from_file_location("work_index", Path(__file__).with_name("work-index.py"))
work_index = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(work_index)


def app_only_ids(plan_text: str) -> set[str]:
    """plan에서 서버 테스트 예외인 ID: "앱에서 확인"(또는 "앱 확인")이 들어간 줄, 또는 제목에 그 말이 들어간 절 아래에 있는 ID.
    "앱"이라는 낱말만으로는 고르지 않는다(증명 문장에 "앱이 …를 보여 준다"처럼 흔히 나와서)."""
    ids: set[str] = set()
    under_app = False
    for line in plan_text.splitlines():
        heading = re.match(r"^#+\s+(.*)$", line)
        if heading:
            under_app = bool(APP_RE.search(heading.group(1)))
            continue
        if under_app or APP_RE.search(line):
            ids.update(ID_RE.findall(line))
    return ids


def declared_ids(spec_text: str) -> list[str]:
    """spec이 새로·바꿈으로 선언한 기능 ID(P- 제외)."""
    decls = work_index.read_decls_text(spec_text)
    return [i for i in decls["새로"] + decls["바꿈"] if not i.startswith("P-")]


def missing_ids(spec_text: str, plan_text: str, tested: set[str]) -> list[str]:
    """인수 테스트가 없는 선언 ID. plan이 "앱에서 확인"으로 적은 ID는 테스트가 없어도 된다(있어도 된다)."""
    app = app_only_ids(plan_text)
    return [i for i in declared_ids(spec_text) if i not in tested and i not in app]


def leads(code: str) -> set[str]:
    return {m.group(1) for m in (LEAD_RE.match(d) for d in DISPLAY_NAME_RE.findall(code)) if m}


class Report:
    def __init__(self, root: Path):
        self.root = root
        self.errors: list[str] = []

    def error(self, path: Path, line: int, message: str) -> None:
        rel = path.relative_to(self.root) if path.is_absolute() else path
        self.errors.append(f"{rel}:{line}: {message}")
        if os.environ.get("GITHUB_ACTIONS"):
            print(f"::error file={rel},line={line}::{message}")


def documented_error_codes(text: str) -> set[str]:
    start = text.find("## 에러 코드")
    body = text[start:].split("\n## ", 1)[0] if start >= 0 else ""
    codes = set(ERROR_ROW_RE.findall(body))
    if "`500 INTERNAL`" in body:
        codes.add("INTERNAL")
    return codes


def line_of(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


def check_tree(root: Path) -> int:
    report = Report(root)
    print("## spec 선언과 인수 테스트")
    print()
    sources = sorted(p for p in (root / ACCEPTANCE).rglob("*.java") if "/support/" not in p.as_posix()) if (root / ACCEPTANCE).exists() else []
    codes = {p: p.read_text(encoding="utf-8") for p in sources}
    tested = set().union(*(leads(c) for c in codes.values())) if codes else set()
    latest, _, _ = work_index.build(root)

    checked: list[str] = []
    folders = sorted(p for p in (root / WORK).iterdir() if p.is_dir() and work_index.FOLDER_RE.match(p.name)) if (root / WORK).exists() else []
    for folder in folders:
        spec, plan = folder / "spec.md", folder / "plan.md"
        if not spec.exists() or not plan.exists():
            continue
        plan_text = plan.read_text(encoding="utf-8")
        if not PROOF_HEADING_RE.search(plan_text):
            continue
        spec_text = spec.read_text(encoding="utf-8")
        if not any(i in tested for i in declared_ids(spec_text)):
            checked.append(f"{folder.name}(빌드 전)")
            continue
        checked.append(folder.name)
        for fid in missing_ids(spec_text, plan_text, tested):
            report.error(plan, 1, f"{fid}: spec이 선언했지만 '{fid} …'로 시작하는 @DisplayName의 인수 테스트가 없다(서버로 확인할 수 없으면 plan에 \"앱에서 확인\"처럼 적는다)")

    conventions = root / CONVENTIONS
    error_codes = documented_error_codes(conventions.read_text(encoding="utf-8")) if conventions.exists() else set()
    for path, code in codes.items():
        for m in DISPLAY_NAME_RE.finditer(code):
            lead = LEAD_RE.match(m.group(1))
            if not lead:
                report.error(path, line_of(code, m.start()), f'@DisplayName이 기능·정책 ID로 시작하지 않는다: "{m.group(1)}"')
            elif lead.group(1) not in latest:
                report.error(path, line_of(code, m.start()), f"@DisplayName의 ID {lead.group(1)}: 어느 작업 폴더 spec에도 최신 ID로 선언돼 있지 않다")
        for regex in (EXPECT_ERROR_RE, JSONPATH_CODE_RE):
            for m in regex.finditer(code):
                if m.group(1) not in error_codes:
                    report.error(path, line_of(code, m.start(1)), f"에러 code {m.group(1)}: conventions.md 에러 표에 없다")

    if not report.errors:
        print("spec 선언과 인수 테스트가 맞아요: " + (", ".join(f"`{c}`" for c in checked) or "증명이 있는 plan.md 없음"))
        return 0
    print("spec 선언과 인수 테스트가 어긋나요. 머지된 인수 테스트는 잠겨 있으니, 빠진 테스트를 더하거나 새 작업 폴더로 바꿔요.")
    print()
    for e in report.errors:
        print(f"- `{e}`")
    return 1


def git(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-c", "core.quotepath=off", *args], capture_output=True, text=True)


def check_ready(ref: str, folder: str) -> int:
    """ref(main)에 승인된 plan과, 그 spec이 선언한 ID의 인수 테스트가 먼저 있는지."""
    plan = git("show", f"{ref}:{WORK}/{folder}/plan.md")
    spec = git("show", f"{ref}:{WORK}/{folder}/spec.md")
    if plan.returncode != 0 or spec.returncode != 0:
        print(f"main에 `{WORK}/{folder}`의 spec.md·plan.md가 없어요. intent → spec → plan 층을 먼저 머지해요.")
        return 1
    if not PROOF_HEADING_RE.search(plan.stdout):
        print(f"main의 `{WORK}/{folder}/plan.md`에 증명 절이 없어요. 플랜 모드로 세운 plan 층을 먼저 머지해요.")
        return 1
    grep = git("grep", "-h", "-E", "@DisplayName", ref, "--", str(ACCEPTANCE))
    missing = missing_ids(spec.stdout, plan.stdout, leads(grep.stdout))
    if missing:
        print(f"`{folder}`의 구현 층인데 이 ID의 인수 테스트가 main에 아직 없어요: {', '.join(missing)}")
        print("tests 층을 먼저 머지하고 `gh stack sync`로 이 층을 다시 올려요.")
        return 1
    print(f"`{folder}`: main에 승인된 plan과 선언한 ID의 인수 테스트가 있어요.")
    return 0


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--ready":
        sys.exit(check_ready(sys.argv[2], sys.argv[3]))
    sys.exit(check_tree(Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()))
