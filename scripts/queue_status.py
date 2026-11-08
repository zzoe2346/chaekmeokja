#!/usr/bin/env python3
"""설계 대기열의 상태를 git과 PR에서만 읽어 표로 보인다. /queue는 대화 기억 대신 이것을 본다.

쓰는 법 (저장소 루트에서, 먼저 git fetch origin):
    python3 -I scripts/queue_status.py [--json]

상태:
    ready     꺼낼 수 있다: 아직 손대지 않았고(plan.md 없음, 층 브랜치·PR 없음) depends가 모두 main에 있다
    waiting   depends를 기다린다
    started   손댄 흔적이 있다. 사람의 답 없이는 다시 꺼내지 않는다. 이유: report.md의 Stopped 줄, 또는
              plan만 있음(/build 시작 전 멈춤) · 층은 있고 PR 없음(/build 중 끊김) · PR 열림(/ship 멈춤)
    skipped   CI가 없는 도메인(worker)이라 /queue가 꺼내지 않는다. ios는 ios-ci가 있어 서버처럼 꺼낸다
    invalid   spec을 읽을 수 없거나 depends가 옛 형식 폴더(2026-10-30-*)를 가리킨다
머지된 폴더는 보이지 않는다. 순서: spec의 `roadmap:` 번호 → 폴더 날짜.
시험할 때는 환경 변수 QUEUE_STATUS_PRS에 PR 목록 JSON 파일을 준다(gh 대신).
"""

import argparse
import json
import os
import re
import subprocess
import sys

GIT = ["git", "-c", "core.quotepath=off"]
FOLDER_RE = re.compile(r'\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9-]*')
OLD_FORMAT = "2026-10-30-"


def git(*args):
    p = subprocess.run(GIT + list(args), capture_output=True, text=True)
    return p.stdout if p.returncode == 0 else None


def refs(pattern):
    out = git("for-each-ref", "--format=%(refname:short)", pattern) or ""
    return [l for l in out.splitlines() if l]


def on_main(folder):
    return git("cat-file", "-e", "origin/main:docs/work/%s/spec.md" % folder) is not None


def open_prs():
    env = os.environ.get("QUEUE_STATUS_PRS")
    if env:
        with open(env) as f:
            return json.load(f)
    p = subprocess.run(["gh", "pr", "list", "--state", "open", "--limit", "200", "--json", "number,headRefName"],
                       capture_output=True, text=True)
    return json.loads(p.stdout) if p.returncode == 0 else []


def depends_of(spec):
    for line in spec.splitlines():
        m = re.match(r'^depends:\s*(.*)$', line.strip())
        if m:
            return FOLDER_RE.findall(m.group(1))
    return []


def roadmap_of(spec):
    m = re.search(r'^roadmap:\s*(\d+)', spec, flags=re.M)
    return int(m.group(1)) if m else 999


def stopped_line(text):
    if not text:
        return None
    m = re.search(r'^Stopped:\s*(.+)$', text, flags=re.M)
    if m and m.group(1).strip().lower() != "none":
        return m.group(1).strip()
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    prs = open_prs()
    local = refs("refs/heads/work/")
    remote = [r[len("origin/"):] for r in refs("refs/remotes/origin/work/")]
    branches = set(local) | set(remote)
    folders = sorted({b.split("/")[1] for b in branches if b.endswith("/docs") and len(b.split("/")) == 3})

    rows = []
    for folder in folders:
        if on_main(folder):
            continue
        docs = "work/%s/docs" % folder
        ref = docs if docs in local else "origin/" + docs
        spec = git("show", "%s:docs/work/%s/spec.md" % (ref, folder))
        row = {"folder": folder, "state": None, "why": "", "depends": [], "roadmap": 999}
        if spec is None:
            row.update(state="invalid", why="docs 브랜치에 spec.md가 없다")
            rows.append(row)
            continue
        deps = depends_of(spec)
        row["depends"], row["roadmap"] = deps, roadmap_of(spec)
        domain = folder[11:].split("-")[0]
        layers = sorted(b for b in branches if b.startswith("work/%s/" % folder) and not b.endswith("/docs"))
        my_prs = [p["number"] for p in prs if p["headRefName"].startswith("work/%s/" % folder)]
        has_plan = git("cat-file", "-e", "%s:docs/work/%s/plan.md" % (ref, folder)) is not None
        report = None
        for b in ([layers[-1]] if layers else []) + [docs]:
            r = b if b in local else "origin/" + b
            report = git("show", "%s:docs/work/%s/report.md" % (r, folder))
            if report:
                break
        stopped = stopped_line(report)
        old = [d for d in deps if d.startswith(OLD_FORMAT)]
        if old:
            row.update(state="invalid", why="depends가 옛 형식 폴더를 가리킨다: %s" % ", ".join(old))
        elif domain == "worker":
            row.update(state="skipped", why="CI가 없는 도메인(%s)" % domain)
        elif stopped or has_plan or layers or my_prs:
            if stopped:
                why = "멈춤: " + stopped
            elif my_prs:
                why = "PR 열림 #%s: /ship이 멈췄거나 사람을 기다린다" % ", #".join(map(str, my_prs))
            elif layers:
                why = "층 %d개, PR 없음: /build 중 끊겼다(/build %s로 이어 간다)" % (len(layers), folder)
            else:
                why = "plan만 있음: /slice 뒤 /build가 시작 전에 멈췄거나 끊겼다"
            row.update(state="started", why=why)
        else:
            waiting = [d for d in deps if not on_main(d)]
            if waiting:
                row.update(state="waiting", why="기다림: " + ", ".join(waiting))
            else:
                row.update(state="ready")
        rows.append(row)

    rows.sort(key=lambda r: (r["roadmap"], r["folder"]))
    if a.json:
        print(json.dumps(rows, ensure_ascii=False, indent=2))
    else:
        if not rows:
            print("대기열이 비었다")
        for r in rows:
            print("%-8s %s  %s" % (r["state"], r["folder"], r["why"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
