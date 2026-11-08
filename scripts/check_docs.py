#!/usr/bin/env python3
"""지침 파일끼리 어긋난 곳을 기계로 찾는다. 다른 파일을 가리키는 곳이 실제로 있는지만 본다(뜻은 보지 않는다).

쓰는 법 (저장소 루트에서):
    python3 -I scripts/check_docs.py

보는 것:
  1. 마크다운 링크 `[..](경로)`의 파일이 있다
  2. 백틱 안의 저장소 경로(`docs/…`, `server/…`, `scripts/…`, `.claude/…`, `.github/…`)가 있다
  3. `파일` "절 이름" 꼴로 가리킨 절이 그 파일에 있다(예: `testing.md` "Acceptance tests")
  4. `/이름`으로 부르는 스킬이 .claude/skills/에 있다
종료 코드: 0 어긋남 없음 / 1 있음
"""

import re
import subprocess
import sys
from pathlib import Path


def repo_root():
    """저장소 루트. git 저장소가 아니면 지금 폴더"""
    p = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True)
    return Path(p.stdout.strip()).resolve() if p.returncode == 0 else Path.cwd().resolve()


ROOT = repo_root()
FILES = (["CLAUDE.md", "docs/README.md", "docs/work/README.md", "docs/open-questions.md"]
         + [str(p) for p in ROOT.glob("*/CLAUDE.md")]
         + [str(p) for p in ROOT.glob(".claude/skills/*/*.md")]
         + [str(p) for p in ROOT.glob(".claude/agents/*.md")]
         + [str(p) for p in ROOT.glob(".claude/rules/*.md")]
         + [str(p) for p in ROOT.glob("docs/dev/*.md")]
         + [str(p) for p in ROOT.glob("docs/common/*.md")]
         + [str(p) for p in ROOT.glob("docs/work/templates/*.md")])
REPO_PATH = re.compile(r'`((?:docs|server|scripts|worker|ios|\.claude|\.github)/[^`\s<>*$]*[^`\s<>*$/.,)])`')
MD_LINK = re.compile(r'\]\(([^)\s#]+)(?:#[^)]*)?\)')
SECTION_REF = re.compile(r'`([\w./-]+\.md)`\s*"([^"]+)"')
SKILL_REF = re.compile(r'(?<![\w/.`])`?/(design|slice|build|ship|queue|[a-z][a-z-]+)\b')
KNOWN_NOT_SKILLS = {"v1", "actuator", "app-config", "me", "library", "books", "sessions", "auth", "clear",
                    "doctor", "dev", "tmp", "private", "var", "usr", "opt", "bin", "etc", "health"}


def headings(path):
    out = set()
    for line in path.read_text().splitlines():
        m = re.match(r'^#{1,6}\s+(.*?)\s*$', line)
        if m:
            out.add(m.group(1).strip("` "))
    return out


def in_nested_worktree(path):
    """저장소 안에 중첩된 .claude/worktrees/ 아래인가. 루트 기준 상대 경로로 본다"""
    try:
        rel = path.resolve().relative_to(ROOT)
    except ValueError:
        return False
    return rel.parts[:2] == (".claude", "worktrees")


def find_md(name, near):
    """짧은 이름(testing.md)을 실제 파일로. 가까운 곳부터"""
    cand = [near.parent / name, ROOT / name]
    cand += sorted(ROOT.glob("docs/**/" + Path(name).name)) + sorted(ROOT.glob("*/" + Path(name).name))
    for c in cand:
        if c.exists() and not in_nested_worktree(c):
            if "/" in name and not str(c).endswith(name):
                continue
            return c
    return None


def main():
    problems = []
    skills = {p.name for p in (ROOT / ".claude/skills").iterdir() if p.is_dir()}
    for f in sorted(set(FILES)):
        path = ROOT / f if not Path(f).is_absolute() else Path(f)
        if not path.exists():
            continue
        rel = path.relative_to(ROOT)
        text = path.read_text()
        # 코드 블록은 줄 수만 남기고 비운다(줄 번호를 맞추려고)
        text_nocode = re.sub(r'```.*?```', lambda m: "\n" * m.group(0).count("\n"), text, flags=re.S)
        is_template = "templates/" in str(rel)
        lines = text_nocode.splitlines()
        for i, line in enumerate(lines, 1):
            branch_ctx = "브랜치" in line or (i > 1 and "브랜치" in lines[i - 2])
            for m in (MD_LINK.finditer(line) if not is_template else []):
                target = m.group(1)
                if re.match(r'^[a-z]+:', target):
                    continue
                if not (path.parent / target).exists():
                    problems.append("%s:%d 링크 대상이 없다: %s" % (rel, i, target))
            for m in (REPO_PATH.finditer(line) if not branch_ctx else []):
                p = m.group(1)
                if "{" in p or "…" in p:
                    continue
                if not (ROOT / p).exists() and not list(ROOT.glob(p)):
                    problems.append("%s:%d 경로가 없다: %s" % (rel, i, p))
            for m in SECTION_REF.finditer(line):
                name, section = m.group(1), m.group(2)
                root_ref = line[:m.start()].rstrip().endswith("루트")
                target = (ROOT / name) if root_ref and (ROOT / name).exists() else find_md(name, path)
                if target is None:
                    problems.append("%s:%d 가리킨 파일이 없다: %s" % (rel, i, name))
                    continue
                hs = headings(target)
                if not any(section == h or h.startswith(section) or section in h for h in hs):
                    problems.append("%s:%d %s 에 \"%s\" 절이 없다" % (rel, i, target.relative_to(ROOT), section))
            for m in SKILL_REF.finditer(line):
                name = m.group(1)
                if name in KNOWN_NOT_SKILLS or name in skills:
                    continue
                if name in ("design", "slice", "build", "ship", "queue"):
                    problems.append("%s:%d 스킬이 없다: /%s" % (rel, i, name))
    for p in problems:
        print(p)
    print("\n지침 파일 %d개, 어긋남 %d개" % (len(set(FILES)), len(problems)))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
