#!/usr/bin/env python3
"""red_check.py·test_names.py·xcresult_junit.py·ios-ci.yml·worker-ci.yml 시험. 임시 git 저장소를 만들고 경우마다 결과를 본다.
gh와 Docker는 쓰지 않는다. red_check.py는 Gradle·uv가 필요해 여기서 돌리지 않고 조각만 본다.

실행: python3 -I scripts/test_scripts.py -v
"""

import contextlib
import json
import os
import subprocess
import sys
import tempfile
import textwrap
import unittest
import unittest.mock
from pathlib import Path

HERE = Path(__file__).resolve().parent
XCRESULT = HERE / "xcresult_junit.py"
IOS_CI = HERE.parent / ".github" / "workflows" / "ios-ci.yml"
WORKER_CI = HERE.parent / ".github" / "workflows" / "worker-ci.yml"
TEST_FILE = "server/src/test/java/com/chaekmeokja/acceptance/bookshelf/ShelfTest.java"
SUPPORT_FILE = "server/src/test/java/com/chaekmeokja/acceptance/support/ApiAssertions.java"

BASE_TEST = textwrap.dedent("""\
    package com.chaekmeokja.acceptance.bookshelf;

    import static com.chaekmeokja.acceptance.support.ApiAssertions.expectError;

    class ShelfTest extends AcceptanceTest {

        @Test
        @DisplayName("LIB-01 V1 남의 책장 → 404 NOT_FOUND")
        void other() {
            var user = signUp();
            clock().advance(Duration.ofMinutes(5));
            expectError(user.api().get().uri("/shelves/x").exchange(), 404, "NOT_FOUND");
        }
    }
    """)


BUILD = 'dependencies {\n\timplementation("org.springframework.boot:spring-boot-starter-webmvc")\n}\n'


def run(cmd, cwd, env=None, check=True):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, env=env)
    if check and p.returncode != 0:
        raise AssertionError("%s\n%s%s" % (cmd, p.stdout, p.stderr))
    return p


class Repo:
    def __init__(self):
        self.dir = Path(tempfile.mkdtemp(prefix="scripts-test-"))
        self.git("init", "-q", "-b", "main")
        self.git("config", "user.email", "t@t")
        self.git("config", "user.name", "t")
        self.write(TEST_FILE, BASE_TEST)
        self.write(SUPPORT_FILE, "public final class ApiAssertions {\n"
                                 "    public static void expectError(Object r, int s, String c) { check(r, s, c); }\n}\n")
        self.write("server/build.gradle.kts", BUILD)
        self.write("server/src/main/resources/db/migration/V1__init.sql", "create table a (id bigint);\n")
        self.write("server/src/main/java/com/chaekmeokja/App.java", "class App {}\n")
        self.commit("chore: base")
        self.bodies = {}

    def git(self, *args):
        return run(["git"] + list(args), self.dir).stdout

    def write(self, path, text):
        f = self.dir / path
        f.parent.mkdir(parents=True, exist_ok=True)
        f.write_text(text)

    def edit(self, path, old, new):
        f = self.dir / path
        text = f.read_text()
        assert old in text, old
        f.write_text(text.replace(old, new))

    def commit(self, msg):
        self.git("add", "-A")
        self.git("commit", "-q", "-m", msg)


def load(module):
    sys.path.insert(0, str(HERE))
    try:
        return __import__(module)
    finally:
        sys.path.pop(0)


class TestNamesTest(unittest.TestCase):
    """소스의 @DisplayName을 실행 결과 이름과 같게 풀어 읽는지. 첫 시험은 검사를 실제로 멈췄던 이름이다."""

    def setUp(self):
        self.t = load("test_names")

    def test_escaped_quotes_are_unescaped(self):
        line = r'    @DisplayName("MY-03 V17 직접 입력 문장 → markType: \"manual\", originalText: null")'
        self.assertEqual(self.t.display_name(line), 'MY-03 V17 직접 입력 문장 → markType: "manual", originalText: null')

    def test_other_escapes(self):
        self.assertEqual(self.t.display_name(r'@DisplayName("A-1 V1 it\'s \\ é")'), "A-1 V1 it's \\ é")

    def test_concatenated_literals(self):
        self.assertEqual(self.t.display_name('@DisplayName("REV-03 V12 " + "남의 세션 → 404")'), "REV-03 V12 남의 세션 → 404")

    def test_no_display_name(self):
        self.assertIsNone(self.t.display_name("    @Test"))

    def test_verify_ids(self):
        v = self.t.verify_ids
        self.assertEqual(v("ADR 0013 V40 완료 → 이벤트 1개"), {40})
        self.assertEqual(v("REV-03 V12 V13 묶음"), {12, 13})
        self.assertEqual(v("완료 V40 → 이벤트"), set())
        self.assertEqual(v("REV-03 V400 묶음"), {400})

    def test_verify_ids_with_particle_or_middle_dot(self):
        # 이름 속 번호 뒤에 한글 조사·가운뎃점이 붙어도 읽는다(#120과 같은 종류). 낱말 속 V는 뺀다
        v = self.t.verify_ids
        self.assertEqual(v("REV-03 V12는 남의 세션 → 404"), {12})
        self.assertEqual(v("REV-03 V12·V13 묶음"), {12, 13})
        self.assertEqual(v("REV-03 XV12 묶음"), set())


class RedMatchTest(unittest.TestCase):
    """검사 red가 더한 테스트를 실행 결과에서 찾는 규칙(이름이 같지 않으면 클래스 + Verify 번호)."""

    def setUp(self):
        self.match = load("red_check").match

    def test_exact_name(self):
        status = {("a.T", "MY-01 V1 x"): "red"}
        self.assertEqual(self.match("a.T", "MY-01 V1 x", status, [("a.T", "MY-01 V1 x")], {}), "red")

    def test_different_text_same_class_and_verify(self):
        status = {("a.T", "MY-01 V1 다른 글자"): "red"}
        self.assertEqual(self.match("a.T", "MY-01 V1 x", status, [("a.T", "MY-01 V1 x")], {}), "red")

    def test_green_counts_as_green(self):
        status = {("a.T", "MY-01 V1 다른 글자"): "green"}
        self.assertEqual(self.match("a.T", "MY-01 V1 x", status, [("a.T", "MY-01 V1 x")], {}), "green")

    def test_other_class_or_older_test_not_used(self):
        status = {("b.T", "MY-01 V1 x2"): "red", ("a.T", "MY-01 V1 옛 테스트"): "green"}
        self.assertIsNone(self.match("a.T", "MY-01 V1 x", status, [("a.T", "MY-01 V1 x")],
                                     {"a.T": {"MY-01 V1 옛 테스트"}}))

    def test_no_verify_id_not_found(self):
        self.assertIsNone(self.match("a.T", "설명만", {("a.T", "설명"): "red"}, [("a.T", "설명만")], {}))


class RedIosNoProjectTest(unittest.TestCase):
    """첫 iOS 층의 테스트 커밋에는 앱 프로젝트가 없다. 빌드할 수 없으니 빌드 실패처럼 더한 테스트를 모두 red로 친다.
    멈췄던 입력: PR #151 검사 red "xcodebuild: error: 'Chaekmeokja.xcodeproj' does not exist." """

    def test_missing_project_counts_as_red(self):
        red_check = load("red_check")
        with tempfile.TemporaryDirectory() as d:
            tree = Path(d)
            (tree / "ios" / "ChaekmeokjaTests").mkdir(parents=True)
            added = [("RootModelTests", "IOS-01 V7 루트 화면 제목은 책먹자다")]
            status, err = red_check.run_ios(tree, added)
        self.assertIsNone(err)
        self.assertEqual(status, {added[0]: "red"})


class RedIosCommandTest(unittest.TestCase):
    """red_check의 iOS 테스트 명령. 임시 worktree 안에 빌드 결과를 두고, 멈추면 끊는다."""

    def load(self):
        sys.path.insert(0, str(HERE))
        import red_check
        sys.path.pop(0)
        return red_check

    def test_derived_data_stays_in_temp_tree(self):
        cmd = self.load().IOS_TEST_CMD
        self.assertIn("-derivedDataPath", cmd)
        self.assertFalse(cmd[cmd.index("-derivedDataPath") + 1].startswith("/"))

    def test_hung_run_is_reported_not_waited(self):
        rc = self.load()
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "ios" / "Chaekmeokja.xcodeproj").mkdir(parents=True)

            def hang(cmd, **kw):
                raise subprocess.TimeoutExpired(cmd, kw.get("timeout"))

            with unittest.mock.patch.object(rc.shutil, "which", lambda _: "/usr/bin/xcodebuild"), \
                    unittest.mock.patch.object(rc.subprocess, "run", hang):
                got, why = rc.run_ios(Path(d), [("S", "IOS-01 V1 x")])
        self.assertIsNone(got)
        self.assertIn("끝나지 않았다", why)


class RedClassifyTest(unittest.TestCase):
    """결과에서 못 찾은 테스트: Verify 번호가 없으면 판정 못 함(unknown), 있으면 돌지 않은 것(missing)."""

    def test_no_verify_id_unknown_not_missing(self):
        classify = load("red_check").classify
        red, green, unknown, missing = classify([("MY-01 V1 x", "red"), ("도메인 규칙 → 거절", None),
                                                 ("MY-01 V2 y", None), ("MY-01 V3 z", "skipped")])
        self.assertEqual((red, green), (["MY-01 V1 x"], []))
        self.assertEqual(unknown, ["도메인 규칙 → 거절"])
        self.assertEqual(missing, ["MY-01 V2 y", "MY-01 V3 z"])


class RedAddedTestsTest(unittest.TestCase):
    """검사 red가 공통 도우미의 자기 시험(가짜 서버 등)은 빼고 본다. 그것은 서버를 확인하지 않아 늘 통과한다."""

    def test_support_tests_skipped(self):
        r = Repo()
        r.write("server/src/test/java/com/chaekmeokja/acceptance/support/FakeApnsTest.java",
                '    @DisplayName("가짜 APNs가 410을 돌려준다")\n    @DisplayName("RVW-01 V9 support에 둔 Verify")\n')
        r.write("server/src/test/java/com/chaekmeokja/acceptance/bookshelf/PushTest.java",
                '    @DisplayName("RVW-01 V3 정한 시각 → 푸시 1개")\n')
        r.commit("test(reminder): 푸시 (RVW-01)")
        red_check = load("red_check")
        cwd = os.getcwd()
        os.chdir(r.dir)
        try:
            added, _ = red_check.added_tests("HEAD")
        finally:
            os.chdir(cwd)
        self.assertEqual(sorted(n for _, n in added), ["RVW-01 V3 정한 시각 → 푸시 1개", "RVW-01 V9 support에 둔 Verify"])

    def test_wrapped_swift_test_name(self):
        """오탐 고침(#181 검사 red): swift-format이 `@Test(` 다음 줄로 감싼 이름도 더한 테스트로 센다."""
        r = Repo()
        path = "ios/Packages/APIClient/Tests/APIClientTests/AuthHeaderTests.swift"
        r.write(path, '    @Test("IOS-12 V3 한 줄")\n    func a() {}\n')
        r.commit("test(ios): 한 줄 (IOS-12)")
        r.write(path, '    @Test("IOS-12 V3 한 줄")\n    func a() {}\n'
                      '    @Test(\n        "IOS-12 V4 감싼 이름"\n    )\n    func b() {}\n')
        r.commit("test(ios): 감싼 이름 (IOS-12)")
        red_check = load("red_check")
        cwd = os.getcwd()
        os.chdir(r.dir)
        try:
            added, before = red_check.added_tests("HEAD")
        finally:
            os.chdir(cwd)
        self.assertEqual(added, [("AuthHeaderTests", "IOS-12 V4 감싼 이름")])
        self.assertEqual(before, {"AuthHeaderTests": {"IOS-12 V3 한 줄"}})


class SwiftTestNamesTest(unittest.TestCase):
    """@Test("…")에서 이름을 읽는다(display_name처럼)."""

    def setUp(self):
        self.t = load("test_names")

    def test_feature_and_verify_id(self):
        name = self.t.swift_test_name('  @Test("IOS-01 V1 설명") func a() {')
        self.assertEqual(name, "IOS-01 V1 설명")
        self.assertEqual(name.split()[0], "IOS-01")
        self.assertEqual(self.t.verify_ids(name), {1})

    def test_description_only_has_no_verify_id(self):
        self.assertEqual(self.t.verify_ids(self.t.swift_test_name('@Test("설명만") func a()')), set())

    def test_escapes_and_traits(self):
        self.assertEqual(self.t.swift_test_name(r'@Test("IOS-01 V2 \"따옴\" \u{e9}", .tags(.x)) func a()'),
                         'IOS-01 V2 "따옴" é')

    def test_unnamed_test(self):
        self.assertIsNone(self.t.swift_test_name("  @Test func a() {"))
        self.assertEqual(self.t.test_name("a/FooTests.swift", '@Test("IOS-01 V1 x")'), "IOS-01 V1 x")
        self.assertIsNone(self.t.test_name("a/FooTest.java", '@Test("IOS-01 V1 x")'))

    def test_wrapped_name_is_joined(self):
        """swift-format은 긴 이름을 `@Test(` 다음 줄로 감싼다(#177~#181). 이어 붙여 한 줄로 읽는다."""
        lines = ["    @Test(", '        "IOS-12 V4 긴 이름"', "    )", "    func a() {}"]
        joined = self.t.join_wrapped(lines)
        self.assertEqual([n for n in map(self.t.swift_test_name, joined) if n], ["IOS-12 V4 긴 이름"])
        # 감싸지 않은 줄과 이름 없는 @Test는 그대로
        self.assertEqual(self.t.join_wrapped(['@Test("IOS-01 V1 x")', "@Test func b()"]),
                         ['@Test("IOS-01 V1 x")', "@Test func b()"])


XCRESULT_SAMPLE = {
    "devices": [{"platform": "iOS Simulator", "deviceName": "iPhone 17"}],
    "testNodes": [{
        "name": "Chaekmeokja", "nodeType": "Test Plan", "result": "Failed", "children": [{
            "name": "ChaekmeokjaTests", "nodeType": "Unit test bundle", "result": "Failed", "children": [{
                "name": "FooTests", "nodeType": "Test Suite", "result": "Failed", "children": [
                    {"name": "IOS-01 V1 통과", "nodeIdentifier": "FooTests/pass()", "nodeType": "Test Case",
                     "result": "Passed"},
                    {"name": "IOS-01 V2 실패", "nodeIdentifier": "FooTests/fail()", "nodeType": "Test Case",
                     "result": "Failed", "children": [
                         {"name": "Expectation failed: x == 2", "nodeType": "Failure Message"}]},
                    {"name": "Inner", "nodeType": "Test Suite", "result": "Skipped", "children": [
                        {"name": "IOS-01 V3 건너뜀", "nodeIdentifier": "FooTests/Inner/skip()", "nodeType": "Test Case",
                         "result": "Skipped", "children": [{"name": "Test skipped: 이유", "nodeType": "Skip Message"}]}]},
                ]}]}]}],
}


class XcresultJunitTest(unittest.TestCase):
    """xcresulttool get test-results tests의 JSON(Xcode 27.2에서 본 모양) → JUnit XML."""

    def test_pass_fail_skip(self):
        import xml.etree.ElementTree as ET
        d = Path(tempfile.mkdtemp(prefix="xcresult-test-"))
        (d / "tests.json").write_text(json.dumps(XCRESULT_SAMPLE))
        run([sys.executable, "-I", str(XCRESULT), str(d / "tests.json"), str(d / "junit/TEST-ios.xml")], d)
        root = ET.parse(d / "junit/TEST-ios.xml").getroot()
        self.assertEqual((root.get("tests"), root.get("failures"), root.get("skipped")), ("3", "1", "1"))
        cases = {tc.get("name"): tc for tc in root.iter("testcase")}
        self.assertEqual({tc.get("classname") for tc in cases.values()}, {"FooTests"})
        self.assertIsNotNone(cases["IOS-01 V2 실패"].find("failure"))
        self.assertIsNotNone(cases["IOS-01 V3 건너뜀"].find("skipped"))
        self.assertEqual(list(cases["IOS-01 V1 통과"]), [])
        # pr_check가 읽는 모양과 맞는다
        got = load("pr_check").read_junit(d / "junit")
        self.assertEqual(got["IOS-01 V1 통과"], "passed")

    def test_unknown_result_is_not_passed(self):
        x = load("xcresult_junit")
        rows = x.cases({"testNodes": [{"nodeType": "Test Suite", "name": "FooTests", "children": [
            {"nodeType": "Test Case", "name": "IOS-01 V1 x", "result": "Expected Failure"},
            {"nodeType": "Test Case", "name": "IOS-01 V2 y"}]}]})
        self.assertEqual([r[2] for r in rows], ["skipped", "error"])


def changes_snippet(workflow=IOS_CI):
    """ci 파일 changes 잡의 id: diff 단계 run 조각. YAML 해석기 없이 들여쓰기로 꺼낸다"""
    lines = workflow.read_text().splitlines()
    start = next(i for i, l in enumerate(lines) if l.strip() == "- id: diff")
    run_at = next(i for i in range(start, len(lines)) if lines[i].strip() == "run: |")
    indent = len(lines[run_at + 1]) - len(lines[run_at + 1].lstrip())
    body = []
    for l in lines[run_at + 1:]:
        if l.strip() and len(l) - len(l.lstrip()) < indent:
            break
        body.append(l[indent:])
    return "\n".join(body) + "\n"


class IosCiChangesTest(unittest.TestCase):
    """ios-ci의 changes가 ios/·server/openapi.yaml 변경일 때만 ios-test를 돌리게 하는지."""

    def outputs(self, paths, with_project=True):
        r = Repo()
        if with_project:
            r.write("ios/Chaekmeokja.xcodeproj/project.pbxproj", "{}\n")
            r.commit("chore: 앱 프로젝트")
        base = r.git("rev-parse", "HEAD").strip()
        for p in paths:
            r.write(p, "x\n")
        r.commit("feat: 바꿈")
        out = r.dir.parent / (r.dir.name + "-gh-output")
        out.write_text("")
        env = dict(os.environ, BASE=base, HEAD=r.git("rev-parse", "HEAD").strip(), GITHUB_OUTPUT=str(out),
                   GITHUB_STEP_SUMMARY=os.devnull)
        run(["bash", "-e", "-c", changes_snippet()], r.dir, env=env)
        return dict(l.split("=", 1) for l in out.read_text().splitlines() if l)

    def test_ios_change_runs_ios_test(self):
        self.assertEqual(self.outputs(["ios/Chaekmeokja/App/A.swift"]), {"ios": "true"})

    def test_docs_change_skips_ios_test(self):
        self.assertEqual(self.outputs(["docs/a.md"]), {"ios": "false"})

    def test_openapi_change_runs_ios_test(self):
        # 패키지 사본이 server/openapi.yaml과 같은지 iOS 테스트가 본다
        self.assertEqual(self.outputs(["server/openapi.yaml"]), {"ios": "true"})

    def test_other_server_change_skips_ios_test(self):
        self.assertEqual(self.outputs(["server/src/main/java/com/chaekmeokja/A.java"]), {"ios": "false"})

    def test_no_app_project_yet_skips_ios_test(self):
        self.assertEqual(self.outputs(["ios/Chaekmeokja/App/A.swift"], with_project=False), {"ios": "false"})


PYPROJECT = textwrap.dedent("""\
    [project]
    name = "chaekmeokja-worker"
    requires-python = ">=3.12"
    dependencies = [
        "psycopg[binary]>=3.2",  # 드라이버
    ]

    [dependency-groups]
    dev = ["pytest>=8"]

    [tool.ruff]
    line-length = 120
    """)


class PytestNamesTest(unittest.TestCase):
    """@pytest.mark.display("…")에서 이름을 읽는다(display_name처럼)."""

    def setUp(self):
        self.t = load("test_names")

    def test_double_and_single_quotes(self):
        self.assertEqual(self.t.pytest_display_name('@pytest.mark.display("WRK-01 V1 가져가기")'), "WRK-01 V1 가져가기")
        self.assertEqual(self.t.pytest_display_name("    @pytest.mark.display('WRK-02 V3 \\'x\\'')"), "WRK-02 V3 'x'")
        self.assertEqual(self.t.verify_ids(self.t.pytest_display_name('@pytest.mark.display("WRK-01 V12 a")')), {12})

    def test_not_a_display_mark(self):
        self.assertIsNone(self.t.pytest_display_name('@pytest.mark.parametrize("x", [1])'))
        self.assertIsNone(self.t.pytest_display_name("def test_a():"))

    def test_by_file_type(self):
        self.assertEqual(self.t.test_name("worker/tests/test_a.py", '@pytest.mark.display("WRK-01 V1 x")'), "WRK-01 V1 x")
        self.assertIsNone(self.t.test_name("worker/tests/test_a.py", '@DisplayName("WRK-01 V1 x")'))


class RedWorkerTest(unittest.TestCase):
    """red_check의 워커 조각. uv·Docker가 필요한 실제 실행은 여기서 하지 않는다."""

    def test_missing_pyproject_counts_as_red(self):
        red_check = load("red_check")
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "worker" / "tests").mkdir(parents=True)
            added = [("tests.test_jobs", "WRK-01 V1 가져가기")]
            status, err = red_check.run_worker(Path(d), added)
        self.assertIsNone(err)
        self.assertEqual(status, {added[0]: "red"})

    def test_collection_error_and_class_tests(self):
        # pytest 8의 실제 모양: 모으기 실패는 classname이 비고 name이 모듈, 클래스 안 테스트는 classname이 모듈.클래스
        red_check = load("red_check")
        xml = ('<testsuites><testsuite>'
               '<testcase classname="" name="tests.test_b"><error message="collection failure"/></testcase>'
               '<testcase classname="tests.test_a" name="WRK-01 V1 통과"/>'
               '<testcase classname="tests.test_a.TestX" name="WRK-01 V2 실패"><failure/></testcase>'
               '</testsuite></testsuites>')
        with tempfile.TemporaryDirectory() as d:
            worker = Path(d) / "worker"
            (worker / "tests").mkdir(parents=True)
            (worker / "pyproject.toml").write_text(PYPROJECT)

            def fake_run(cmd, cwd, **kw):
                self.assertIn("--continue-on-collection-errors", cmd)
                self.assertEqual(sorted(cmd[-2:]), ["tests/test_a.py", "tests/test_b.py"])
                out = Path(cwd) / "build" / "test-results" / "TEST-red.xml"
                out.parent.mkdir(parents=True)
                out.write_text(xml)
                return subprocess.CompletedProcess(cmd, 1, "", "")

            added = [("tests.test_a", "WRK-01 V1 통과"), ("tests.test_a", "WRK-01 V2 실패"),
                     ("tests.test_b", "WRK-01 V3 없는 코드")]
            with unittest.mock.patch.object(red_check.subprocess, "run", fake_run), \
                    unittest.mock.patch.object(red_check.shutil, "which", lambda _: "/usr/bin/uv"):
                status, err = red_check.run_worker(Path(d), added)
        self.assertIsNone(err)
        self.assertEqual([status[k] for k in added], ["green", "red", "red"])

    def test_added_worker_tests_and_support_skipped(self):
        r = Repo()
        r.write("worker/tests/support/test_fake_voyage.py", '@pytest.mark.display("가짜 Voyage가 벡터를 돌려준다")\n')
        r.write("worker/tests/test_jobs.py", '@pytest.mark.display("WRK-01 V1 가져가기")\n')
        r.commit("test(worker): 가져가기 (WRK-01)")
        red_check = load("red_check")
        cwd = os.getcwd()
        os.chdir(r.dir)
        try:
            added, _ = red_check.added_tests("HEAD")
        finally:
            os.chdir(cwd)
        self.assertEqual(added, [("tests.test_jobs", "WRK-01 V1 가져가기")])


class WorkerCiChangesTest(unittest.TestCase):
    """worker-ci의 changes가 worker/·서버 마이그레이션 변경일 때만, 워커 프로젝트가 있을 때만 worker-test를 돌리게 하는지."""

    def outputs(self, paths, with_project=True):
        r = Repo()
        if with_project:
            r.write("worker/pyproject.toml", PYPROJECT)
            r.commit("chore: 워커 프로젝트")
        base = r.git("rev-parse", "HEAD").strip()
        for p in paths:
            r.write(p, "x\n")
        r.commit("feat: 바꿈")
        out = r.dir.parent / (r.dir.name + "-gh-output")
        out.write_text("")
        env = dict(os.environ, BASE=base, HEAD=r.git("rev-parse", "HEAD").strip(), GITHUB_OUTPUT=str(out),
                   GITHUB_STEP_SUMMARY=os.devnull)
        run(["bash", "-e", "-c", changes_snippet(WORKER_CI)], r.dir, env=env)
        return dict(l.split("=", 1) for l in out.read_text().splitlines() if l)

    def test_worker_change_runs_worker_test(self):
        self.assertEqual(self.outputs(["worker/src/chaekmeokja_worker/jobs.py"]), {"worker": "true"})

    def test_migration_change_runs_worker_test(self):
        self.assertEqual(self.outputs(["server/src/main/resources/db/migration/V99__x.sql"]), {"worker": "true"})

    def test_other_server_change_skips_worker_test(self):
        self.assertEqual(self.outputs(["server/src/main/java/com/chaekmeokja/A.java", "docs/a.md"]), {"worker": "false"})

    def test_no_worker_project_yet_skips_worker_test(self):
        self.assertEqual(self.outputs([".github/workflows/worker-ci.yml"], with_project=False), {"worker": "false"})


class NulEscapeNameTest(unittest.TestCase):
    """PR #506(SEO-206)에서 표에서 뺀 이름: 소스 `(\\u0000)`은 JUnit 결과처럼 `(\u0000)` 글자로 읽는다(NUL로 풀지 않는다)."""

    def test_nul_escape_is_read_as_text(self):
        t = load("test_names")
        line = ('\t@DisplayName("FEEL V20 memo에 NUL 문자(\\\\u0000)가 든 PUT → 422 VALIDATION_FAILED, '
                'details.fields.memo, 있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200")')
        name = t.display_name(line)
        self.assertEqual(name, "FEEL V20 memo에 NUL 문자(\\u0000)가 든 PUT → 422 VALIDATION_FAILED, "
                               "details.fields.memo, 있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200")
        self.assertNotIn("\0", name)


class RedDeviceTest(unittest.TestCase):
    """red_check의 iOS 기기. 병렬 워커가 전용 시뮬레이터를 쓰도록 `--device`나 RED_CHECK_DEVICE로 받는다.
    안 주면 지금처럼 iPhone 17이다(SEO-216)."""

    def setUp(self):
        self.rc = load("red_check")

    def parse(self, argv, env_device=None):
        with unittest.mock.patch.dict(os.environ):
            os.environ.pop("RED_CHECK_DEVICE", None)
            if env_device is not None:
                os.environ["RED_CHECK_DEVICE"] = env_device
            return self.rc.parse_args(argv)

    def test_default_device_is_iphone_17(self):
        a = self.parse(["abc1234"])
        self.assertEqual((a.commit, a.json, a.device), ("abc1234", False, "iPhone 17"))

    def test_device_from_flag(self):
        a = self.parse(["abc1234", "--device", "iPhone 16e", "--json"])
        self.assertEqual((a.commit, a.json, a.device), ("abc1234", True, "iPhone 16e"))

    def test_device_from_env(self):
        self.assertEqual(self.parse(["abc1234"], env_device="iPhone 17 Pro").device, "iPhone 17 Pro")

    def test_flag_wins_over_env(self):
        self.assertEqual(self.parse(["abc1234", "--device", "iPhone 16e"], env_device="iPhone 17 Pro").device,
                         "iPhone 16e")

    def test_ios_test_cmd_uses_device(self):
        cmd = self.rc.ios_test_cmd("iPhone 16e")
        self.assertEqual(cmd[cmd.index("-destination") + 1], "platform=iOS Simulator,name=iPhone 16e")
        # 대조군: 기기만 바뀌고 나머지는 지금 명령과 같다. 기본 기기면 지금 명령 그대로다
        self.assertEqual(self.rc.ios_test_cmd("iPhone 17"), self.rc.IOS_TEST_CMD)
        rest = [x for x in cmd if x != "platform=iOS Simulator,name=iPhone 16e"]
        self.assertEqual(rest, [x for x in self.rc.IOS_TEST_CMD if x != "platform=iOS Simulator,name=iPhone 17"])

    def xcodebuild_destination(self, **kw):
        seen = []
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "ios" / "Chaekmeokja.xcodeproj").mkdir(parents=True)

            def fake_run(cmd, **_):
                seen.append(list(cmd))
                return subprocess.CompletedProcess(cmd, 0, "", "")

            with unittest.mock.patch.object(self.rc.shutil, "which", lambda _: "/usr/bin/xcodebuild"), \
                    unittest.mock.patch.object(self.rc.subprocess, "run", fake_run):
                self.rc.run_ios(Path(d), [("S", "IOS-01 V1 x")], **kw)
        builds = [c for c in seen if c and c[0] == "xcodebuild"]
        self.assertEqual(len(builds), 1, seen)
        return builds[0][builds[0].index("-destination") + 1]

    def test_run_ios_uses_given_device(self):
        self.assertEqual(self.xcodebuild_destination(device="iPhone 16e"), "platform=iOS Simulator,name=iPhone 16e")

    def test_run_ios_default_device(self):
        """대조군: 기기를 안 넘기면 지금처럼 iPhone 17"""
        self.assertEqual(self.xcodebuild_destination(), "platform=iOS Simulator,name=iPhone 17")

    def main_device(self, argv, env_device=None):
        """명령으로 돌렸을 때 run_ios가 받은 기기. git·테스트 실행은 가짜로 바꿔 끼운다"""
        got = []

        def fake_run_ios(tree, added, device="iPhone 17"):
            got.append(device)
            return {key: "red" for key in added}, None

        added = [("RootModelTests", "IOS-01 V7 루트 화면 제목")]
        with unittest.mock.patch.dict(os.environ), \
                unittest.mock.patch.object(sys, "argv", ["red_check.py"] + argv), \
                unittest.mock.patch.object(self.rc, "added_tests", lambda commit: (added, {})), \
                unittest.mock.patch.object(self.rc, "git", lambda *a: ""), \
                unittest.mock.patch.object(self.rc.subprocess, "run",
                                           lambda cmd, **kw: subprocess.CompletedProcess(cmd, 0, "", "")), \
                unittest.mock.patch.object(self.rc, "run_ios", fake_run_ios), \
                contextlib.redirect_stdout(open(os.devnull, "w")):
            os.environ.pop("RED_CHECK_DEVICE", None)
            if env_device is not None:
                os.environ["RED_CHECK_DEVICE"] = env_device
            code = self.rc.main()
        self.assertEqual(code, 0)
        return got

    def test_main_passes_device_to_ios_run(self):
        self.assertEqual(self.main_device(["abc1234", "--json", "--device", "iPhone 16e"]), ["iPhone 16e"])
        self.assertEqual(self.main_device(["abc1234", "--json"], env_device="iPhone 17 Pro"), ["iPhone 17 Pro"])
        # 대조군: 둘 다 없으면 iPhone 17
        self.assertEqual(self.main_device(["abc1234", "--json"]), ["iPhone 17"])


if __name__ == "__main__":
    unittest.main()
