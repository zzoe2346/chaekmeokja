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

# -I로 돌려도 옆 파일을 읽게 한다
sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_names  # noqa: E402

SUPPORT = "server/src/test/java/com/chaekmeokja/acceptance/support/"
GIT = ["git", "-c", "color.ui=never", "-c", "core.quotepath=off"]


def git(*args):
    return subprocess.run(GIT + list(args), capture_output=True, text=True, check=True).stdout


def class_name(path):
    return path[len("server/src/test/java/"):-5].replace("/", ".")


def added_tests(commit):
    """T가 더한 테스트 [(클래스, 이름)]와, 그 파일들에 T 전부터 있던 이름 {클래스: 이름 집합}"""
    out = git("diff", "--no-ext-diff", "-U0", commit + "^", commit, "--", "server/src/test/java")
    added, before, cur = [], {}, None
    for line in out.splitlines():
        if line.startswith("+++ b/"):
            cur = line[6:]
        elif line.startswith("+") and cur:
            n = test_names.display_name(line)
            # 공통 도우미의 자기 시험(가짜 서버 등)은 서버를 확인하지 않아 늘 통과한다. V 번호가 없으면 Verify 테스트가 아니니 뺀다
            if n is not None and cur.startswith(SUPPORT) and not test_names.verify_ids(n):
                continue
            if n is not None:
                added.append((class_name(cur), n))
                if class_name(cur) not in before:
                    p = subprocess.run(GIT + ["show", "%s^:%s" % (commit, cur)], capture_output=True, text=True)
                    old = p.stdout.splitlines() if p.returncode == 0 else []
                    before[class_name(cur)] = {x for x in map(test_names.display_name, old) if x is not None}
    return added, before


def match(cls, name, status, added, before):
    """더한 테스트 하나의 결과: red/green/skipped/None(못 찾음).

    이름이 그대로 있으면 그것을 쓴다. 없으면(소스와 결과의 이름 글자가 다를 때) 같은 클래스에서 같은 Verify 번호를 단
    결과 중 T 전부터 있던 것과 다른 더한 테스트의 것을 뺀 나머지로 본다. 모두 실패해야 red다.
    """
    if (cls, name) in status:
        return status[(cls, name)]
    vids = test_names.verify_ids(name)
    if not vids:
        return None
    taken = {n for c, n in added if c == cls} | before.get(cls, set())
    hits = [st for (c, n), st in status.items()
            if c == cls and n not in taken and vids & test_names.verify_ids(n)]
    if not hits:
        return None
    if "green" in hits:
        return "green"
    return "red" if all(h == "red" for h in hits) else "skipped"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("commit")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    added, before = added_tests(a.commit)
    classes = {c for c, _ in added}
    if not added:
        print("이 커밋이 더한 @DisplayName이 없다(공통 도우미 밖)", file=sys.stderr)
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
                key = (tc.get("classname").split("$")[0], tc.get("name"))
                status[key] = "red" if failed else ("skipped" if skipped else "green")
    finally:
        subprocess.run(GIT + ["worktree", "remove", "--force", str(tree)], capture_output=True)
        shutil.rmtree(work, ignore_errors=True)

    red, green, unknown, missing = classify([(n, match(c, n, status, added, before)) for c, n in added])
    if missing:
        print("돌지 않았거나 건너뛴 테스트: " + "; ".join(missing[:3]), file=sys.stderr)
        return 2
    if a.json:
        print(json.dumps({"commit": a.commit, "red": red, "green": green, "unknown": unknown}, ensure_ascii=False))
    else:
        for n in red:
            print("RED   " + n)
        for n in green:
            print("GREEN " + n)
        for n in unknown:
            print("?     " + n)
        print("\n구현 전 실패 %d개, 통과 %d개, 판정 못 함 %d개" % (len(red), len(green), len(unknown)))
    return 1 if green else 0


def classify(got):
    """[(이름, match 결과)] → (red, green, unknown, missing).

    결과에서 못 찾은 테스트 중 Verify 번호가 없는 것(단위 테스트 등)은 클래스 + 번호로 다시 찾을 길이 없다.
    이름 글자만 다를 수 있으니 실패로 치지 않고 unknown(판정 못 함)으로 둔다. Verify 번호가 있는데 못 찾으면
    그 Verify 테스트가 돌지 않은 것이라 missing(돌리지 못함)이다.
    """
    red = [n for n, st in got if st == "red"]
    green = [n for n, st in got if st == "green"]
    rest = [n for n, st in got if st not in ("red", "green")]
    unknown = [n for n, st in got if st is None and not test_names.verify_ids(n)]
    missing = [n for n in rest if n not in unknown]
    return red, green, unknown, missing


if __name__ == "__main__":
    sys.exit(main())
