#!/usr/bin/env python3
"""몰아 보기: main에 머지된 작업 폴더 중 사람이 아직 보지 않은 것의 볼 거리를 한 목록으로 보인다.

쓰는 법 (저장소 루트에서, 먼저 git fetch origin):
    python3 -I scripts/review_digest.py [--json]

- 머지된 것: origin/main의 docs/work/<폴더>/report.md 중 `Reviewed:`가 없거나 none인 것에서 Read first 불릿과
  Risk decisions 표의 kept 줄을 뽑는다. 옛 형식 폴더(2026-10-30-*)는 뺀다.
- 머지 전에 멈춘 것: main에 없는 폴더의 work/<폴더>/* 브랜치(로컬과 origin) report.md에 `Stopped:`가 none이 아니면
  Stopped와 Read first를 뽑는다. `Stopped:`는 머지 전 브랜치에만 있다.
- 다 본 머지된 폴더는 report.md의 `Reviewed: none`을 날짜로 바꾼다(docs/work/README.md "몰아 보기").
"""

import argparse
import json
import re
import subprocess
import sys

GIT = ["git", "-c", "core.quotepath=off"]
REF = "origin/main"
OLD_FORMAT = "2026-10-30-"
FOLDER_RE = re.compile(r'^\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9-]*$')


def git(*args):
    p = subprocess.run(GIT + list(args), capture_output=True, text=True)
    return p.stdout if p.returncode == 0 else None


def folders():
    out = git("ls-tree", "--name-only", "%s:docs/work" % REF) or ""
    return sorted(f for f in out.splitlines() if FOLDER_RE.match(f) and not f.startswith(OLD_FORMAT))


def branch_reports():
    """main에 없는 폴더마다 (브랜치, report.md 내용) 목록. 로컬 브랜치를 먼저 본다."""
    out = {}
    names = (git("for-each-ref", "--format=%(refname:short)", "refs/heads/work/", "refs/remotes/origin/work/") or "").split()
    for ref in names:
        m = re.match(r'^(?:origin/)?work/([^/]+)/[^/]+$', ref)
        if not m or not FOLDER_RE.match(m.group(1)) or m.group(1).startswith(OLD_FORMAT):
            continue
        folder = m.group(1)
        if git("cat-file", "-e", "%s:docs/work/%s/spec.md" % (REF, folder)) is not None:
            continue
        text = git("show", "%s:docs/work/%s/report.md" % (ref, folder))
        if text is not None:
            out.setdefault(folder, []).append((ref, text))
    return out


def reviewed(text):
    return any(v.strip().lower() not in ("", "none") for v in re.findall(r'^Reviewed:\s*(.*)$', text, flags=re.M))


def line_value(text, key):
    m = re.search(r'^%s:\s*(.*)$' % key, text, flags=re.M)
    if not m:
        return None
    v = m.group(1).strip()
    return None if v.lower() in ("", "none") else v


def section(text, title):
    m = re.search(r'^## %s\s*$(.*?)(?=^## |\Z)' % re.escape(title), text, flags=re.M | re.S)
    if not m:
        return ""
    return re.sub(r'<!--.*?-->', '', m.group(1), flags=re.S)


def bullets(body):
    return [l.strip()[2:].strip() for l in body.splitlines() if l.strip().startswith("- ")]


def kept_risks(body):
    rows = [l.strip() for l in body.splitlines() if l.strip().startswith("|")]
    if len(rows) < 2:
        return []
    head = [c.strip().lower() for c in rows[0].strip("|").split("|")]
    if "decision" not in head:
        return []
    di = head.index("decision")
    out = []
    for r in rows[2:]:
        cells = [c.strip() for c in r.strip("|").split("|")]
        if len(cells) > di and cells[di].lower() == "kept":
            out.append(" · ".join(c for i, c in enumerate(cells) if i != di and c))
    return out


def merged_items(text):
    items = [("Read first", b) for b in bullets(section(text, "Read first"))]
    items += [("Kept risk", k) for k in kept_risks(section(text, "Risk decisions"))]
    return items


def stopped_items(ref, text):
    items = [("Stopped", "%s (%s)" % (line_value(text, "Stopped"), ref))]
    items += [("Read first", b) for b in bullets(section(text, "Read first"))]
    return items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    if git("rev-parse", "--verify", "-q", REF) is None:
        print("%s가 없다. git fetch origin 뒤 다시 돌린다" % REF, file=sys.stderr)
        return 2
    result = []
    for f in folders():
        text = git("show", "%s:docs/work/%s/report.md" % (REF, f))
        if text is None or reviewed(text):
            continue
        result.append({"folder": f, "merged": True, "items": [{"kind": k, "text": t} for k, t in merged_items(text)]})
    for f, reports in sorted(branch_reports().items()):
        hit = next(((ref, t) for ref, t in reports if line_value(t, "Stopped")), None)
        if hit:
            result.append({"folder": f, "merged": False, "items": [{"kind": k, "text": t} for k, t in stopped_items(*hit)]})
    if a.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    if not result:
        print("몰아 보기: 아직 안 본 폴더 없음")
        return 0
    print("몰아 보기: 아직 안 본 폴더 %d개 (%s)" % (len(result), ", ".join(
        r["folder"] + ("" if r["merged"] else " 머지 전 멈춤") for r in result)))
    n = 0
    for r in result:
        print()
        if not r["items"]:
            print("    %s · 볼 것 없음 (Reviewed만 달면 된다)" % r["folder"])
        for it in r["items"]:
            n += 1
            print("[%d] %s · %s" % (n, r["folder"], it["kind"]))
            print("    - %s" % it["text"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
