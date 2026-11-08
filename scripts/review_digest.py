#!/usr/bin/env python3
"""몰아 보기: main에 머지된 작업 폴더 중 사람이 아직 보지 않은 것의 볼 거리를 한 목록으로 보인다.

쓰는 법 (저장소 루트에서, 먼저 git fetch origin):
    python3 -I scripts/review_digest.py [--json]

- 머지된 것: origin/main의 docs/work/<폴더>/report.md 중 `Reviewed:`가 없거나 none인 것에서 Read first 불릿과
  Risk decisions 표의 kept 줄을 뽑는다. 옛 형식 폴더(2026-10-30-*)는 뺀다.
- 머지 전에 멈춘 것: main에 없는 폴더의 work/<폴더>/* 브랜치(로컬과 origin) report.md에 `Stopped:`가 none이 아니면
  Stopped와 Read first를 뽑는다. `Stopped:`는 머지 전 브랜치에만 있다.
- 다 본 머지된 폴더는 report.md의 `Reviewed: none`을 날짜로 바꾼다(docs/work/README.md "몰아 보기").

사람이 한 번에 읽을 만큼만 보인다(`--all`이면 다 보인다):
- Read first는 폴더마다 앞의 다섯 줄까지.
- kept 위험은 Low와, 같은 스택의 뒤 단위가 다룬다고 적은 것(Why에 "같은 스택", "한꺼번에 머지", "단위 N이/가 …")을 뺀다.
  스택은 한꺼번에 머지되므로 그 위험은 머지된 main에 없다.
- 모두 합쳐 30줄까지. 넘으면 Stopped → Read first → High → Medium 순으로 남기고, 뺀 줄 수를 폴더마다 적는다.
"""

import argparse
import json
import re
import subprocess
import sys

GIT = ["git", "-c", "core.quotepath=off"]
REF = "origin/main"
OLD_FORMAT = "2026-10-30-"
READ_FIRST_MAX = 5
TOTAL_MAX = 30
# 같은 스택의 뒤 단위·다른 Verify가 다룬다고 적은 kept 위험
LATER_IN_STACK = re.compile(r'같은 스택|한꺼번에 머지|(단위 ?\d+|V\d+)[^.]*?(가|이|은|는|에서|에) [^.]*?(더한다|푼다|본다|맡는다|확인한다|처리한다|한다|막는다|바꾼다|있다)')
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


def kept_risks(body, everything=False):
    """kept 줄 [(심각도, 글)]. everything이 아니면 Low와 같은 스택의 뒤 단위가 다루는 것은 뺀다."""
    rows = [l.strip() for l in body.splitlines() if l.strip().startswith("|")]
    if len(rows) < 2:
        return []
    head = [c.strip().lower() for c in rows[0].strip("|").split("|")]
    if "decision" not in head:
        return []
    di = head.index("decision")
    si = head.index("severity") if "severity" in head else None
    wi = head.index("why") if "why" in head else None
    out = []
    for r in rows[2:]:
        cells = [c.strip() for c in r.strip("|").split("|")]
        if len(cells) <= di or cells[di].lower() != "kept":
            continue
        sev = cells[si].lower() if si is not None and len(cells) > si else ""
        why = cells[wi] if wi is not None and len(cells) > wi else ""
        if not everything and (sev == "low" or LATER_IN_STACK.search(why)):
            continue
        out.append((sev, " · ".join(c for i, c in enumerate(cells) if i != di and c)))
    return out


RANK = {"Stopped": 0, "Read first": 1, "high": 2, "medium": 3}


def merged_items(text, everything=False):
    """[(종류, 글, 순위)]"""
    rf = bullets(section(text, "Read first"))
    if not everything and len(rf) > READ_FIRST_MAX:
        rf = rf[:READ_FIRST_MAX] + ["외 %d줄은 report.md Read first" % (len(rf) - READ_FIRST_MAX)]
    items = [("Read first", b, RANK["Read first"]) for b in rf]
    items += [("Kept risk", k, RANK.get(sev, 4)) for sev, k in kept_risks(section(text, "Risk decisions"), everything)]
    return items


def cap(result, limit):
    """모두 합쳐 limit줄까지. 순위가 낮은 줄부터 빼고, 뺀 수를 폴더의 hidden에 적는다.
    같은 순위 안에서는 폴더를 돌아가며 남긴다(앞 폴더가 자리를 다 차지하지 않게)."""
    flat = sorted((it["rank"], ii, ri) for ri, r in enumerate(result) for ii, it in enumerate(r["items"]))
    flat = [(n, ri, ii) for n, ii, ri in flat]
    keep = {(ri, ii) for _, ri, ii in flat[:limit]}
    for ri, r in enumerate(result):
        r["hidden"] = sum(1 for ii in range(len(r["items"])) if (ri, ii) not in keep)
        r["items"] = [it for ii, it in enumerate(r["items"]) if (ri, ii) in keep]


def stopped_items(ref, text):
    items = [("Stopped", "%s (%s)" % (line_value(text, "Stopped"), ref), RANK["Stopped"])]
    items += [("Read first", b, RANK["Read first"]) for b in bullets(section(text, "Read first"))]
    return items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--all", action="store_true", help="거르지 않고 다 보인다")
    a = ap.parse_args()
    if git("rev-parse", "--verify", "-q", REF) is None:
        print("%s가 없다. git fetch origin 뒤 다시 돌린다" % REF, file=sys.stderr)
        return 2
    result = []
    for f in folders():
        text = git("show", "%s:docs/work/%s/report.md" % (REF, f))
        if text is None or reviewed(text):
            continue
        result.append({"folder": f, "merged": True,
                       "items": [{"kind": k, "text": t, "rank": n} for k, t, n in merged_items(text, a.all)]})
    for f, reports in sorted(branch_reports().items()):
        hit = next(((ref, t) for ref, t in reports if line_value(t, "Stopped")), None)
        if hit:
            result.append({"folder": f, "merged": False,
                           "items": [{"kind": k, "text": t, "rank": n} for k, t, n in stopped_items(*hit)]})
    cap(result, 10 ** 9 if a.all else TOTAL_MAX)
    for r in result:
        for it in r["items"]:
            del it["rank"]
    if a.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return 0
    if not result:
        print("몰아 보기: 아직 안 본 폴더 없음")
        return 0
    print("몰아 보기: 아직 안 본 폴더 %d개 (%s)" % (len(result), ", ".join(
        r["folder"] + ("" if r["merged"] else " 머지 전 멈춤") for r in result)))
    if not a.all:
        print("Low와 같은 스택의 뒤 단위가 다룬 kept는 뺐고, Read first는 폴더마다 %d줄, 모두 %d줄까지다(--all로 다 본다)" % (READ_FIRST_MAX, TOTAL_MAX))
    n = 0
    for r in result:
        print()
        if not r["items"] and not r["hidden"]:
            print("    %s · 볼 것 없음 (Reviewed만 달면 된다)" % r["folder"])
        for it in r["items"]:
            n += 1
            print("[%d] %s · %s" % (n, r["folder"], it["kind"]))
            print("    - %s" % it["text"])
        if r["hidden"]:
            print("    %s · 30줄을 넘어 뺀 %d줄 (--all로 본다)" % (r["folder"], r["hidden"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
