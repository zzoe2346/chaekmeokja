#!/usr/bin/env python3
"""구현 전 실패 확인. 테스트 커밋 T는 테스트만 바꾸므로, T를 그대로 받으면 "아래 층 코드 + 이 층 테스트"다.
거기서 T가 더한 @DisplayName 테스트를 돌려, 모두 실패하는지 본다. 구현 없이 통과하는 테스트는 아무것도 확인하지 않는다.

쓰는 법 (저장소 루트에서, Docker 필요):
    python3 -I scripts/red_check.py <T 커밋> [--json]

종료 코드: 0 새 테스트가 모두 실패했다 / 1 구현 없이 통과한 테스트가 있다 / 2 돌리지 못했다(컴파일 실패, Docker 없음 등)
"""

import argparse
import json
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

GIT = ["git", "-c", "color.ui=never", "-c", "core.quotepath=off"]


def git(*args):
    return subprocess.run(GIT + list(args), capture_output=True, text=True, check=True).stdout


def added_display_names(commit):
    """T가 더한 @DisplayName 문자열과 그 파일의 테스트 클래스"""
    out = git("diff", "--no-ext-diff", "-U0", commit + "^", commit, "--", "server/src/test/java")
    names, classes, cur = [], set(), None
    for line in out.splitlines():
        if line.startswith("+++ b/"):
            cur = line[6:]
        elif line.startswith("+") and cur:
            m = re.search(r'@DisplayName\("(.*)"\)', line)
            if m:
                names.append(m.group(1))
                classes.add(cur[len("server/src/test/java/"):-5].replace("/", "."))
    return names, classes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("commit")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    names, classes = added_display_names(a.commit)
    if not names:
        print("이 커밋이 더한 @DisplayName이 없다", file=sys.stderr)
        return 2
    work = Path(tempfile.mkdtemp(prefix="red-check-"))
    tree = work / "tree"
    try:
        git("worktree", "add", "--detach", str(tree), a.commit)
        cmd = ["./gradlew", "test", "--no-daemon", "-q", "--continue"]
        for c in sorted(classes):
            cmd += ["--tests", c]
        p = subprocess.run(cmd, cwd=tree / "server", capture_output=True, text=True)
        results = tree / "server" / "build" / "test-results" / "test"
        if not results.exists():
            tail = (p.stdout + p.stderr).strip().splitlines()[-5:]
            print("테스트가 돌지 않았다(컴파일 실패?): " + " / ".join(tail), file=sys.stderr)
            return 2
        status = {}
        for f in results.glob("TEST-*.xml"):
            for tc in ET.parse(f).getroot().iter("testcase"):
                failed = tc.find("failure") is not None or tc.find("error") is not None
                skipped = tc.find("skipped") is not None
                status[tc.get("name")] = "red" if failed else ("skipped" if skipped else "green")
    finally:
        subprocess.run(GIT + ["worktree", "remove", "--force", str(tree)], capture_output=True)
        shutil.rmtree(work, ignore_errors=True)

    red = [n for n in names if status.get(n) == "red"]
    green = [n for n in names if status.get(n) == "green"]
    missing = [n for n in names if status.get(n) not in ("red", "green")]
    if missing:
        print("돌지 않았거나 건너뛴 테스트: " + "; ".join(missing[:3]), file=sys.stderr)
        return 2
    if a.json:
        print(json.dumps({"commit": a.commit, "red": red, "green": green}, ensure_ascii=False))
    else:
        for n in red:
            print("RED   " + n)
        for n in green:
            print("GREEN " + n)
        print("\n구현 전 실패 %d개, 통과 %d개" % (len(red), len(green)))
    return 1 if green else 0


if __name__ == "__main__":
    sys.exit(main())
