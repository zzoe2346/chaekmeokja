#!/usr/bin/env python3
"""구현 전 실패 확인. 테스트 커밋 T는 테스트만 바꾸므로, T를 그대로 받으면 "아래 층 코드 + 이 층 테스트"다.
거기서 T가 더한 테스트(Java @DisplayName, Swift @Test("…"))를 돌려, 모두 실패하는지 본다.
구현 없이 통과하는 테스트는 아무것도 확인하지 않는다.

쓰는 법 (저장소 루트에서. 서버 테스트는 Docker, iOS 테스트는 Xcode와 시뮬레이터 iPhone 17이 필요):
    python3 -I scripts/red_check.py <T 커밋> [--json]

iOS 테스트는 빌드가 안 되는 것(없는 타입을 부르는 테스트)도 실패로 친다. Swift는 컴파일이 안 되면 돌 수 없기 때문이다.
종료 코드: 0 새 테스트가 모두 실패했다 / 1 구현 없이 통과한 테스트가 있다 / 2 돌리지 못했다(Java 컴파일 실패, Docker 없음 등)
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
import xcresult_junit  # noqa: E402

SUPPORT = "server/src/test/java/com/chaekmeokja/acceptance/support/"
GIT = ["git", "-c", "color.ui=never", "-c", "core.quotepath=off"]
IOS_TEST = re.compile(r'^ios/(ChaekmeokjaTests/|Packages/[^/]+/Tests/).*\.swift$')
# ios/CLAUDE.md "명령"의 테스트 명령과 같다
IOS_TEST_CMD = ["xcodebuild", "test", "-project", "Chaekmeokja.xcodeproj", "-scheme", "Chaekmeokja",
                "-testPlan", "Chaekmeokja", "-destination", "platform=iOS Simulator,name=iPhone 17",
                "-resultBundlePath", "build/test.xcresult"]


def git(*args):
    return subprocess.run(GIT + list(args), capture_output=True, text=True, check=True).stdout


def class_name(path):
    """Java는 패키지까지 붙인 클래스, Swift는 파일 이름 = 스위트 이름"""
    if path.endswith(".swift"):
        return Path(path).stem
    return path[len("server/src/test/java/"):-5].replace("/", ".")


def is_test_file(path):
    return path.startswith("server/src/test/java") or IOS_TEST.match(path) is not None


def added_tests(commit):
    """T가 더한 테스트 [(클래스, 이름)]와, 그 파일들에 T 전부터 있던 이름 {클래스: 이름 집합}"""
    out = git("diff", "--no-ext-diff", "-U0", commit + "^", commit, "--", "server/src/test/java", "ios")
    added, before, cur = [], {}, None
    for line in out.splitlines():
        if line.startswith("+++ "):
            cur = line[6:] if line.startswith("+++ b/") and is_test_file(line[6:]) else None
        elif line.startswith("+") and cur:
            n = test_names.test_name(cur, line)
            # 공통 도우미의 자기 시험(가짜 서버 등)은 서버를 확인하지 않아 늘 통과한다. V 번호가 없으면 Verify 테스트가 아니니 뺀다
            if n is not None and cur.startswith(SUPPORT) and not test_names.verify_ids(n):
                continue
            if n is not None:
                added.append((class_name(cur), n))
                if class_name(cur) not in before:
                    p = subprocess.run(GIT + ["show", "%s^:%s" % (commit, cur)], capture_output=True, text=True)
                    old = p.stdout.splitlines() if p.returncode == 0 else []
                    before[class_name(cur)] = {x for x in (test_names.test_name(cur, o) for o in old) if x is not None}
    return added, before


def run_server(tree, classes):
    """{(클래스, 이름): red/green/skipped}, 돌지 않았으면 None과 이유"""
    cmd = ["./gradlew", "test", "--no-daemon", "-q", "--continue"]
    for c in sorted(classes):
        cmd += ["--tests", c]
    p = subprocess.run(cmd, cwd=tree / "server", capture_output=True, text=True)
    results = tree / "server" / "build" / "test-results" / "test"
    if not results.exists():
        tail = (p.stdout + p.stderr).strip().splitlines()[-5:]
        return None, "테스트가 돌지 않았다(컴파일 실패?): " + " / ".join(tail)
    status = {}
    for f in results.glob("TEST-*.xml"):
        for tc in ET.parse(f).getroot().iter("testcase"):
            failed = tc.find("failure") is not None or tc.find("error") is not None
            skipped = tc.find("skipped") is not None
            key = (tc.get("classname").split("$")[0], tc.get("name"))
            status[key] = "red" if failed else ("skipped" if skipped else "green")
    return status, None


def build_failed(output):
    return "the build failed" in output or "BUILD FAILED" in output


def run_ios(tree, added_ios):
    """iOS 테스트 계획 전체를 돌린다. 빌드가 안 되면 더한 테스트를 모두 실패(red)로 친다"""
    ios = tree / "ios"
    if not (ios / "Chaekmeokja.xcodeproj").exists():
        # 첫 iOS 층의 테스트 커밋에는 앱 프로젝트가 아직 없다. 테스트를 빌드할 수 없으니 빌드 실패와 같다
        return {key: "red" for key in added_ios}, None
    if shutil.which("xcodebuild") is None:
        return None, "xcodebuild가 없다(Xcode 필요)"
    p = subprocess.run(IOS_TEST_CMD, cwd=ios, capture_output=True, text=True)
    output = p.stdout + p.stderr
    rows = []
    bundle = ios / "build" / "test.xcresult"
    if bundle.exists():
        q = subprocess.run(["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", str(bundle)],
                           capture_output=True, text=True)
        if q.returncode == 0:
            rows = xcresult_junit.cases(json.loads(q.stdout))
    if not rows:
        if p.returncode != 0 and build_failed(output):
            return {key: "red" for key in added_ios}, None
        tail = output.strip().splitlines()[-5:]
        return None, "iOS 테스트가 돌지 않았다: " + " / ".join(tail)
    to = {"passed": "green", "failed": "red", "error": "red", "skipped": "skipped"}
    return {(cls, name): to[st] for cls, name, st, _ in rows}, None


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
    if not added:
        print("이 커밋이 더한 @DisplayName·@Test(\"…\")가 없다(공통 도우미 밖)", file=sys.stderr)
        return 2
    # Java 클래스 이름에는 늘 패키지(점)가 붙고, Swift 스위트 이름에는 없다
    added_ios = [(c, n) for c, n in added if "." not in c]
    classes = {c for c, _ in added if "." in c}
    work = Path(tempfile.mkdtemp(prefix="red-check-"))
    tree = work / "tree"
    status = {}
    try:
        git("worktree", "add", "--detach", str(tree), a.commit)
        for wanted, run in [(classes, lambda: run_server(tree, classes)), (added_ios, lambda: run_ios(tree, added_ios))]:
            if not wanted:
                continue
            got, why = run()
            if got is None:
                print(why, file=sys.stderr)
                return 2
            status.update(got)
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
