#!/usr/bin/env python3
"""구현 전 실패 확인. 테스트 커밋 T는 테스트만 바꾸므로, T를 그대로 받으면 "아래 층 코드 + 이 층 테스트"다.
거기서 T가 더한 테스트(Java @DisplayName, Swift @Test("…"), 워커 @pytest.mark.display("…"))를 돌려, 모두 실패하는지 본다.
구현 없이 통과하는 테스트는 아무것도 확인하지 않는다.

쓰는 법 (저장소 루트에서. 서버·워커 테스트는 Docker, 워커는 uv도, iOS 테스트는 Xcode와 시뮬레이터가 필요):
    python3 -I scripts/red_check.py <T 커밋> [--json] [--device <시뮬레이터 이름>]

iOS 기기는 --device, 없으면 환경 변수 RED_CHECK_DEVICE, 둘 다 없으면 "iPhone 17"이다.
병렬 워커는 자기 전용 시뮬레이터 이름을 준다(공용 iPhone 17을 같이 쓰면 테스트 호스트가 죽는다).

iOS 테스트는 빌드가 안 되는 것(없는 타입을 부르는 테스트)도 실패로 친다. Swift는 컴파일이 안 되면 돌 수 없기 때문이다.
워커 테스트도 같다. 모듈을 불러오지 못해 모으기에서 실패한 파일(없는 코드를 import)의 테스트는 실패로 친다.
종료 코드: 0 새 테스트가 모두 실패했다 / 1 구현 없이 통과한 테스트가 있다 / 2 돌리지 못했다(Java 컴파일 실패, Docker 없음 등)
"""

import argparse
import json
import os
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
WORKER_TESTS = "worker/tests/"
WORKER_SUPPORT = WORKER_TESTS + "support/"
# 워커 테스트 명령(uv run pytest)과 같다. 결과 파일 이름이 다르고, 한 파일의 모으기 실패가
# 나머지 파일을 멈추지 않게 --continue-on-collection-errors를 붙인다
WORKER_TEST_CMD = ["uv", "run", "pytest", "--continue-on-collection-errors",
                   "--junitxml=build/test-results/TEST-red.xml"]
GIT = ["git", "-c", "color.ui=never", "-c", "core.quotepath=off"]
IOS_TEST = re.compile(r'^ios/(ChaekmeokjaTests/|Packages/[^/]+/Tests/).*\.swift$')
DEFAULT_DEVICE = "iPhone 17"
DEVICE_ENV = "RED_CHECK_DEVICE"


def ios_test_cmd(device):
    """.claude/rules/ios.md "명령"의 테스트 명령과 같다. 빌드 결과는 임시 worktree 안에 두어 끝나면 같이 지운다
    (없으면 층마다 ~/Library/Developer/Xcode/DerivedData에 폴더가 하나씩 쌓인다)"""
    return ["xcodebuild", "test", "-project", "Chaekmeokja.xcodeproj", "-scheme", "Chaekmeokja",
            "-testPlan", "Chaekmeokja", "-destination", "platform=iOS Simulator,name=%s" % device,
            "-resultBundlePath", "build/test.xcresult", "-derivedDataPath", "build/DerivedData"]


IOS_TEST_CMD = ios_test_cmd(DEFAULT_DEVICE)
# 전체 iOS 테스트는 보통 10분 안에 끝난다. 남은 testmanagerd가 시뮬레이터를 잡으면 끝나지 않는다
IOS_TEST_TIMEOUT = 1800


def git(*args):
    return subprocess.run(GIT + list(args), capture_output=True, text=True, check=True).stdout


def class_name(path):
    """Java는 패키지까지 붙인 클래스, Swift는 파일 이름 = 스위트 이름, 파이썬은 worker/ 기준 모듈(tests.test_jobs)"""
    if path.endswith(".swift"):
        return Path(path).stem
    if path.startswith(WORKER_TESTS):
        return path[len("worker/"):-3].replace("/", ".")
    return path[len("server/src/test/java/"):-5].replace("/", ".")


def is_test_file(path):
    return (path.startswith("server/src/test/java") or IOS_TEST.match(path) is not None
            or (path.startswith(WORKER_TESTS) and path.endswith(".py")))


def added_tests(commit):
    """T가 더한 테스트 [(클래스, 이름)]와, 그 파일들에 T 전부터 있던 이름 {클래스: 이름 집합}"""
    out = git("diff", "--no-ext-diff", "-U0", commit + "^", commit, "--", "server/src/test/java", "ios", "worker/tests")
    # 파일별로 더한 줄을 모은다. 감싼 `@Test(` 다음 줄의 이름을 이어 읽으려면 한 파일의 줄이 함께 있어야 한다
    files, cur = [], None
    for line in out.splitlines():
        if line.startswith("+++ "):
            cur = line[6:] if line.startswith("+++ b/") and is_test_file(line[6:]) else None
            if cur:
                files.append((cur, []))
        elif line.startswith("+") and cur:
            files[-1][1].append(line[1:])
    added, before = [], {}
    for cur, lines in files:
        for line in test_names.join_wrapped(lines):
            n = test_names.test_name(cur, line)
            # 공통 도우미의 자기 시험(가짜 서버 등)은 서버를 확인하지 않아 늘 통과한다. V 번호가 없으면 Verify 테스트가 아니니 뺀다
            if n is not None and cur.startswith((SUPPORT, WORKER_SUPPORT)) and not test_names.verify_ids(n):
                continue
            if n is not None:
                added.append((class_name(cur), n))
                if class_name(cur) not in before:
                    p = subprocess.run(GIT + ["show", "%s^:%s" % (commit, cur)], capture_output=True, text=True)
                    old = p.stdout.splitlines() if p.returncode == 0 else []
                    names = (test_names.test_name(cur, o) for o in test_names.join_wrapped(old))
                    before[class_name(cur)] = {x for x in names if x is not None}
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
            key = ((tc.get("classname") or "").split("$")[0], tc.get("name"))
            status[key] = "red" if failed else ("skipped" if skipped else "green")
    return status, None


def build_failed(output):
    return "the build failed" in output or "BUILD FAILED" in output


def run_ios(tree, added_ios, device=DEFAULT_DEVICE):
    """iOS 테스트 계획 전체를 device 시뮬레이터에서 돌린다. 빌드가 안 되면 더한 테스트를 모두 실패(red)로 친다"""
    ios = tree / "ios"
    if not (ios / "Chaekmeokja.xcodeproj").exists():
        # 첫 iOS 층의 테스트 커밋에는 앱 프로젝트가 아직 없다. 테스트를 빌드할 수 없으니 빌드 실패와 같다
        return {key: "red" for key in added_ios}, None
    if shutil.which("xcodebuild") is None:
        return None, "xcodebuild가 없다(Xcode 필요)"
    try:
        p = subprocess.run(ios_test_cmd(device), cwd=ios, capture_output=True, text=True, timeout=IOS_TEST_TIMEOUT)
    except subprocess.TimeoutExpired:
        return None, "iOS 테스트가 %d초 안에 끝나지 않았다(멈춤, 남은 testmanagerd가 시뮬레이터를 잡았을 수 있다)" % IOS_TEST_TIMEOUT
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


def run_worker(tree, added_worker):
    """더한 테스트가 있는 워커 테스트 파일만 돌린다. 프로젝트가 없거나 모듈을 불러오지 못하면 그 파일의 테스트를 red로 친다"""
    worker = tree / "worker"
    if not (worker / "pyproject.toml").exists():
        # 첫 워커 층의 테스트 커밋에는 pyproject.toml이 아직 없다(테스트 커밋은 테스트만 바꾼다). 돌릴 수 없으니 실패와 같다
        return {key: "red" for key in added_worker}, None
    if shutil.which("uv") is None:
        return None, "uv가 없다(워커 테스트에 필요)"
    modules = sorted({c for c, _ in added_worker})
    files = [m.replace(".", "/") + ".py" for m in modules]
    p = subprocess.run(WORKER_TEST_CMD + files, cwd=worker, capture_output=True, text=True)
    result = worker / "build" / "test-results" / "TEST-red.xml"
    if not result.exists():
        tail = (p.stdout + p.stderr).strip().splitlines()[-5:]
        return None, "워커 테스트가 돌지 않았다: " + " / ".join(tail)
    status, broken = {}, set()
    for tc in ET.parse(result).getroot().iter("testcase"):
        cls = tc.get("classname") or ""
        failed = tc.find("failure") is not None or tc.find("error") is not None
        if not cls and failed:
            # 모으기 실패: classname이 비고 name이 모듈(tests.test_jobs)이다
            broken.add(tc.get("name"))
            continue
        # 클래스 안 테스트(tests.test_jobs.TestX)도 모듈로 묶는다
        mod = next((m for m in modules if cls == m or cls.startswith(m + ".")), cls)
        skipped = tc.find("skipped") is not None
        status[(mod, tc.get("name"))] = "red" if failed else ("skipped" if skipped else "green")
    for key in added_worker:
        if key[0] in broken:
            status[key] = "red"
    return status, None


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


def parse_args(argv=None):
    """명령 인자. device는 --device, 없으면 환경 변수 RED_CHECK_DEVICE, 둘 다 없으면 iPhone 17"""
    ap = argparse.ArgumentParser()
    ap.add_argument("commit")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--device", help="iOS 테스트를 돌릴 시뮬레이터 이름(기본: $%s 또는 %s)" % (DEVICE_ENV, DEFAULT_DEVICE))
    a = ap.parse_args(argv)
    a.device = a.device or os.environ.get(DEVICE_ENV) or DEFAULT_DEVICE
    return a


def main(argv=None):
    a = parse_args(argv)

    added, before = added_tests(a.commit)
    if not added:
        print("이 커밋이 더한 @DisplayName·@Test(\"…\")·@pytest.mark.display가 없다(공통 도우미 밖)", file=sys.stderr)
        return 2
    # Java 클래스 이름에는 늘 패키지(점)가 붙고, Swift 스위트 이름에는 없다. 워커 모듈은 tests.로 시작한다
    added_worker = [(c, n) for c, n in added if c.startswith("tests.")]
    added_ios = [(c, n) for c, n in added if "." not in c]
    classes = {c for c, _ in added if "." in c and not c.startswith("tests.")}
    work = Path(tempfile.mkdtemp(prefix="red-check-"))
    tree = work / "tree"
    status = {}
    try:
        git("worktree", "add", "--detach", str(tree), a.commit)
        for wanted, run in [(classes, lambda: run_server(tree, classes)), (added_ios, lambda: run_ios(tree, added_ios, a.device)),
                            (added_worker, lambda: run_worker(tree, added_worker))]:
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
