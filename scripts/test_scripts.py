#!/usr/bin/env python3
"""ship_check.py·queue_status.py·review_digest.py·check_docs.py·xcresult_junit.py·ios-ci.yml·worker-ci.yml 시험. 임시 git 저장소에 main과 작업 폴더 스택을 흉내 내고 경우마다 결과를 본다.
gh와 Docker는 쓰지 않는다(층 목록과 PR은 환경 변수로 준다). red_check.py는 Gradle·uv가 필요해 여기서 돌리지 않고 조각만 본다.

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
SHIP = HERE / "ship_check.py"
QUEUE = HERE / "queue_status.py"
DOCS = HERE / "check_docs.py"
DIGEST = HERE / "review_digest.py"
XCRESULT = HERE / "xcresult_junit.py"
IOS_CI = HERE.parent / ".github" / "workflows" / "ios-ci.yml"
WORKER_CI = HERE.parent / ".github" / "workflows" / "worker-ci.yml"
FOLDER = "2026-12-01-book-shelf"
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

SPEC = textwrap.dedent("""\
    # Spec: 책장

    intent: [intent.md](intent.md) · previous: none
    depends: none
    roadmap: 3

    ## Design

    ## Decisions

    - Dependencies: software.amazon.awssdk:s3 (사진 업로드 URL)

    ## Verify

    - V2 (LIB-01) 내 책장 → 200

    ## Deferred

    none
    """)

REPORT = textwrap.dedent("""\
    # Report: 책장

    Stopped: none

    ## Read first

    ## Risk decisions

    | Risk | Severity | Decision | Why | PR |
    | --- | --- | --- | --- | --- |
    | 경계 | Medium | kept | 결과 같음 | #2 |
    """)

GOOD_BODY = textwrap.dedent("""\
    ## Why

    책장.

    ## Review focus

    - Reversible: yes
    - Risk decisions: fixed 0, kept 1 (report.md)
    - Changed expectations: none
    - Unfixed high: none

    ## Scope
    """)

BUILD = 'dependencies {\n\timplementation("org.springframework.boot:spring-boot-starter-webmvc")\n}\n'

V2_TEST = textwrap.dedent("""\
    package com.chaekmeokja.acceptance.bookshelf;

    class MineTest extends AcceptanceTest {

        @Test
        @DisplayName("LIB-01 V2 내 책장 → 200")
        void mine() {
            signUp().api().get().uri("/shelves/me").exchange().expectStatus().isOk();
        }
    }
    """)


def run(cmd, cwd, env=None, check=True):
    p = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, env=env)
    if check and p.returncode != 0:
        raise AssertionError("%s\n%s%s" % (cmd, p.stdout, p.stderr))
    return p


class Repo:
    def __init__(self):
        self.dir = Path(tempfile.mkdtemp(prefix="ship-test-"))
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

    def docs_layer(self, spec=SPEC, report=REPORT):
        self.git("switch", "-q", "-c", "work/%s/docs" % FOLDER, "main")
        self.write("docs/work/%s/intent.md" % FOLDER, "# Intent\n")
        self.write("docs/work/%s/spec.md" % FOLDER, spec)
        self.commit("docs(book): 책장 intent·spec")
        self.write("docs/work/%s/plan.md" % FOLDER, "# Plan\n")
        self.write("docs/work/%s/report.md" % FOLDER, report)
        self.commit("docs(book): 책장 plan")

    def unit_layer(self, name="shelf"):
        self.git("switch", "-q", "-c", "work/%s/%s" % (FOLDER, name))
        self.write("server/src/test/java/com/chaekmeokja/acceptance/bookshelf/MineTest.java", V2_TEST)
        self.commit("test(book): 책장 인수 테스트 (LIB-01)")
        self.write("server/src/main/java/com/chaekmeokja/book/Shelf.java", "class Shelf {}\n")
        self.commit("feat(book): 책장 (LIB-01)")

    def ship(self, layers, extra=()):
        lines = []
        for i, (head, body) in enumerate(layers):
            base = layers[i - 1][0] if i else "main"
            bf = self.dir.parent / ("%s-body-%d.md" % (self.dir.name, i))
            bf.write_text(body)
            lines.append("%d\t%s\t%s\t%s" % (i + 1, head, base, bf))
        lf = self.dir.parent / ("%s-layers.tsv" % self.dir.name)
        lf.write_text("\n".join(lines) + "\n")
        env = dict(os.environ, SHIP_CHECK_LAYERS=str(lf))
        return run([sys.executable, "-I", str(SHIP), FOLDER, "--skip-ci", "--main", "main"] + list(extra),
                   self.dir, env=env, check=False)

    def standard(self, unit_body=GOOD_BODY):
        return [("work/%s/docs" % FOLDER, GOOD_BODY), ("work/%s/shelf" % FOLDER, unit_body)]


class ShipCheckTest(unittest.TestCase):

    def setUp(self):
        self.r = Repo()
        self.r.docs_layer()
        self.r.unit_layer()

    def assertFails(self, p, needle):
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(needle, p.stdout)

    def test_clean_stack_passes(self):
        p = self.r.ship(self.r.standard())
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("머지해도 된다", p.stdout)

    def test_feat_commit_touching_existing_test_fails(self):
        self.r.edit(TEST_FILE, '404, "NOT_FOUND"', '200, "OK"')
        self.r.commit("feat(book): 고침")
        self.assertFails(self.r.ship(self.r.standard()), "구현 커밋")

    def test_feat_commit_commenting_out_assertion_fails(self):
        # 지운 줄 없이 더하기만으로 단언을 끄는 수법
        self.r.edit(TEST_FILE, "        expectError(", "        /*\n        expectError(")
        self.r.edit(TEST_FILE, '"NOT_FOUND");\n', '"NOT_FOUND");\n        */\n')
        self.r.commit("feat(book): 고침")
        self.assertFails(self.r.ship(self.r.standard()), "구현 커밋")

    def test_test_commit_commenting_out_assertion_fails(self):
        self.r.edit(TEST_FILE, "        expectError(", "        /*\n        expectError(")
        self.r.edit(TEST_FILE, '"NOT_FOUND");\n', '"NOT_FOUND");\n        */\n')
        self.r.commit("test(book): 테스트 더하기 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "주석으로 감쌌다")

    def test_shadowing_support_helper_fails(self):
        self.r.edit(TEST_FILE, "    @Test\n", "    private static void expectError(Object r, int s, String c) {\n    }\n\n    @Test\n")
        self.r.commit("test(book): 시계 준비 고침 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "static import를 가린다")

    def test_overwriting_actual_with_if_fails(self):
        self.r.edit(TEST_FILE, "        var user = signUp();\n",
                    "        var user = signUp();\n        if (System.nanoTime() > 0) status = 404;\n")
        self.r.commit("test(book): 준비 고침 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "판정을 끌 수 있는 줄")

    def test_setup_fix_changing_setup_only_is_note(self):
        self.r.edit(TEST_FILE, "        var user = signUp();\n", "        var user = refreshed(signUp());\n")
        self.r.commit("test(book): 토큰 갱신 준비 고침 (LIB-01)")
        p = self.r.ship(self.r.standard())
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("Changed setup", p.stdout)

    def test_setup_fix_changing_test_property_source_is_note(self):
        # #156에서 멈춘 입력: @TestPropertySource는 준비 줄이다. @Test로 잘못 보면 안 된다
        self.r.edit(TEST_FILE, "class ShelfTest extends AcceptanceTest {\n",
                    '@TestPropertySource(properties = "chaekmeokja-test.openapi.build=first")\n'
                    "class ShelfTest extends AcceptanceTest {\n")
        self.r.commit("test(book): 테스트 더하기 (LIB-01)")
        self.r.edit(TEST_FILE, "openapi.build=first", "openapi.build=second")
        self.r.commit("test(book): 문서 설정 준비 고침 (LIB-01)")
        p = self.r.ship(self.r.standard())
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("Changed setup", p.stdout)

    def test_setup_fix_removing_test_annotation_still_fails(self):
        # 대조군: @Test 자체를 지우는 것은 그대로 판정 줄이다
        self.r.edit(TEST_FILE, "    @Test\n", "")
        self.r.commit("test(book): 준비 고침 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "판정 줄")

    def test_setup_fix_changing_expectation_fails(self):
        self.r.edit(TEST_FILE, '404, "NOT_FOUND"', '200, "OK"')
        self.r.commit("test(book): 준비 고침 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "판정 줄")

    def test_setup_fix_changing_clock_advance_fails(self):
        # 시간 시나리오에서 시계 이동 값은 입력이다
        self.r.edit(TEST_FILE, "ofMinutes(5)", "ofMinutes(1)")
        self.r.commit("test(book): 시계 준비 고침 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "판정 줄")

    def test_first_test_commit_with_main_code_fails(self):
        self.r.git("switch", "-q", "-c", "work/%s/extra" % FOLDER)
        self.r.write("server/src/test/java/com/chaekmeokja/acceptance/bookshelf/XTest.java", V2_TEST.replace("MineTest", "XTest"))
        self.r.write("server/src/main/java/com/chaekmeokja/book/X.java", "class X {}\n")
        self.r.commit("test(book): 테스트와 구현을 같이 (LIB-01)")
        layers = self.r.standard() + [("work/%s/extra" % FOLDER, GOOD_BODY)]
        self.assertFails(self.r.ship(layers), "테스트 밖 파일")

    def test_scoring_and_resources_paths_fail(self):
        self.r.write("server/src/test/resources/junit-platform.properties", "x=1\n")
        self.r.write("server/src/test/java/com/chaekmeokja/ArchitectureRulesTest.java", "class A {}\n")
        self.r.write(".github/workflows/x.yml", "on: push\n")
        self.r.write("worker/main.py", "print(1)\n")
        self.r.commit("feat(book): 여기저기")
        p = self.r.ship(self.r.standard())
        for path in ["junit-platform.properties", "ArchitectureRulesTest.java", ".github/workflows/x.yml", "worker/main.py"]:
            self.assertIn(path, p.stdout)
        self.assertEqual(p.returncode, 1)

    def test_spec_change_above_docs_layer_fails(self):
        self.r.edit("docs/work/%s/spec.md" % FOLDER, "- V2 (LIB-01) 내 책장 → 200\n", "")
        self.r.commit("feat(book): Verify 줄이기")
        self.assertFails(self.r.ship(self.r.standard()), "spec.md")

    def test_support_change_fails_and_addition_is_note(self):
        self.r.edit(SUPPORT_FILE, "check(r, s, c);", "")
        self.r.commit("test(book): 도우미 (LIB-01)")
        self.assertFails(self.r.ship(self.r.standard()), "공통 도우미의 있던 코드")

    def test_changing_helper_made_in_this_stack_is_note(self):
        # 단위 1이 만든 도우미를 단위 2가 고친다. main에 없던 것이라 옛 테스트가 기대지 않는다
        helper = "server/src/test/java/com/chaekmeokja/acceptance/support/ShelfBase.java"
        self.r.write(helper, "public abstract class ShelfBase extends AcceptanceTest {\n    int pool() { return 5; }\n}\n")
        self.r.commit("test(book): 책장 바탕 (LIB-01)")
        self.r.git("switch", "-q", "-c", "work/%s/shelf2" % FOLDER)
        self.r.edit(helper, "return 5;", "return 2;")
        self.r.commit("test(book): 책장 바탕 준비 고침 (LIB-01)")
        layers = self.r.standard() + [("work/%s/shelf2" % FOLDER, GOOD_BODY)]
        p = self.r.ship(layers)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("이 스택이 만든 공통 도우미를 고쳤다", p.stdout)

    def test_support_addition_is_note(self):
        self.r.edit(SUPPORT_FILE, "\n}\n", "\n    public static void expectOk(Object r) { check(r, 200, null); }\n}\n")
        self.r.commit("test(book): 도우미 더하기 (LIB-01)")
        p = self.r.ship(self.r.standard())
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("공통 도우미에 더했다", p.stdout)

    def test_dependency_in_spec_passes_and_other_fails(self):
        self.r.edit("server/build.gradle.kts", "}\n", '\timplementation("software.amazon.awssdk:s3")\n}\n')
        self.r.commit("feat(book): s3")
        p = self.r.ship(self.r.standard())
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("적힌 의존성", p.stdout)
        self.r.edit("server/build.gradle.kts", "}\n", '\timplementation("org.projectlombok:lombok")\n}\n')
        self.r.commit("feat(book): lombok")
        self.assertFails(self.r.ship(self.r.standard()), "org.projectlombok:lombok")

    def test_build_file_non_dependency_line_fails(self):
        self.r.edit("server/build.gradle.kts", "}\n", "}\ntasks.test { enabled = false }\n")
        self.r.commit("feat(book): 테스트 끄기")
        self.assertFails(self.r.ship(self.r.standard()), "의존성이 아닌 줄")

    def test_migration_rules(self):
        self.r.write("server/src/main/resources/db/migration/V2__shelf.sql", "create table s (id bigint);\n")
        self.r.commit("feat(book): 표")
        self.assertEqual(self.r.ship(self.r.standard()).returncode, 0)
        self.r.write("server/src/main/resources/db/migration/V3__drop.sql", "-- 정리\nalter table a drop column id;\n")
        self.r.commit("feat(book): 칼럼 지우기")
        self.assertFails(self.r.ship(self.r.standard()), "DROP COLUMN".lower().split()[0])
        self.r.git("reset", "-q", "--hard", "HEAD~1")
        self.r.edit("server/src/main/resources/db/migration/V1__init.sql", "bigint", "text")
        self.r.commit("feat(book): 옛 파일 고침")
        self.assertFails(self.r.ship(self.r.standard()), "있던 마이그레이션")

    def test_migration_number_not_above_main_fails(self):
        self.r.write("server/src/main/resources/db/migration/V1__again.sql", "create table b (id bigint);\n")
        self.r.commit("feat(book): 번호 겹침")
        self.assertFails(self.r.ship(self.r.standard()), "번호가 main의 마지막")

    def test_review_focus_extra_bullet_fails(self):
        body = GOOD_BODY.replace("- Unfixed high: none", "- Unfixed high: none\n- api.java:12 남의 책이 보인다")
        self.assertFails(self.r.ship(self.r.standard(body)), "정해지지 않은 줄")

    def test_review_focus_unfixed_high_fails(self):
        body = GOOD_BODY.replace("- Unfixed high: none", "- Unfixed high: Api.java:12 남의 책이 보인다")
        self.assertFails(self.r.ship(self.r.standard(body)), "고치지 않은 높음")

    def test_review_focus_template_comment_only_passes(self):
        # 템플릿 안내 주석은 지워지고, Changed setup 아래 줄은 된다
        body = GOOD_BODY.replace("- Changed expectations: none",
                                 "- Changed expectations: none <!-- 안내 -->\n  - Changed setup: 시계 토큰 갱신")
        p = self.r.ship(self.r.standard(body))
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_missing_unfixed_high_line_fails(self):
        body = GOOD_BODY.replace("- Unfixed high: none\n", "")
        self.assertFails(self.r.ship(self.r.standard(body)), "Unfixed high")

    def test_high_kept_in_report_fails(self):
        self.r.edit("docs/work/%s/report.md" % FOLDER, "| 경계 | Medium | kept |", "| 경계 | High | kept |")
        self.r.commit("feat(book): report")
        self.assertFails(self.r.ship(self.r.standard()), "고치지 않고 둔 높음")

    def test_verify_missing_in_source_fails(self):
        self.r.edit("docs/work/%s/spec.md" % FOLDER, "## Deferred", "- V3 (LIB-01) 없는 시나리오 → 200\n\n## Deferred")
        self.r.git("switch", "-q", "work/%s/docs" % FOLDER)
        self.r.commit("docs(book): V3")
        self.r.git("switch", "-q", "work/%s/shelf" % FOLDER)
        self.r.git("rebase", "-q", "work/%s/docs" % FOLDER)
        self.assertFails(self.r.ship(self.r.standard()), "V3")

    def test_junit_skipped_or_commented_name_fails(self):
        junit = self.r.dir.parent / (self.r.dir.name + "-junit")
        junit.mkdir()
        (junit / "TEST-x.xml").write_text(
            '<testsuite><testcase classname="com.chaekmeokja.acceptance.bookshelf.MineTest" name="LIB-01 V2 내 책장 → 200">'
            '<skipped/></testcase>'
            '<testcase classname="com.chaekmeokja.acceptance.bookshelf.ShelfTest" name="LIB-01 V1 남의 책장 → 404 NOT_FOUND"/>'
            '</testsuite>')
        p = self.r.ship(self.r.standard(), ["--junit", str(junit)])
        self.assertFails(p, "V2 테스트가 skipped")

    def test_junit_name_from_unchanged_class_does_not_count(self):
        # 이 스택이 바꾸지 않은 클래스(다른 기능)의 같은 V 번호는 치지 않는다
        junit = self.r.dir.parent / (self.r.dir.name + "-junit")
        junit.mkdir()
        (junit / "TEST-x.xml").write_text(
            '<testsuite><testcase classname="com.chaekmeokja.acceptance.bookshelf.ShelfTest" name="LIB-01 V2 남의 책장 → 404"/>'
            '</testsuite>')
        self.assertFails(self.r.ship(self.r.standard(), ["--junit", str(junit)]), "V2 를 확인하는 테스트가 실행되지 않았다")

    def test_junit_all_passed(self):
        junit = self.r.dir.parent / (self.r.dir.name + "-junit")
        junit.mkdir()
        (junit / "TEST-x.xml").write_text(
            '<testsuite><testcase classname="com.chaekmeokja.acceptance.bookshelf.MineTest" name="LIB-01 V2 내 책장 → 200"/>'
            '</testsuite>')
        p = self.r.ship(self.r.standard(), ["--junit", str(junit)])
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        self.assertIn("Verify 1개 중 1개가 실행·통과", p.stdout)

    def test_stack_behind_main_fails(self):
        self.r.git("switch", "-q", "main")
        self.r.write("README.md", "x\n")
        self.r.commit("chore: 도구 PR")
        self.assertFails(self.r.ship(self.r.standard()), "최신 main 위에 있지 않다")

    def test_old_format_spec_is_env_error(self):
        r = Repo()
        r.docs_layer(spec="# Spec\n\n## Verify\n\n- 로그인 된다\n")
        r.unit_layer()
        self.assertEqual(r.ship(r.standard()).returncode, 2)


class CheckCiTest(unittest.TestCase):
    """검사 1. gh 대신 pr_checks를 바꿔 끼운다."""

    def run_check(self, required_list, everything):
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import ship_check
        sys.path.pop(0)
        original = ship_check.pr_checks
        ship_check.pr_checks = lambda pr, required: required_list if required else everything
        try:
            res = ship_check.Result()
            with open(os.devnull, "w") as null, contextlib.redirect_stdout(null):
                ship_check.check_ci(res, "layer", 1)
            return res
        finally:
            ship_check.pr_checks = original

    def test_required_checks_green_passes(self):
        res = self.run_check([{"name": "server-test", "bucket": "pass"}], [])
        self.assertFalse(res.failed)

    def test_no_required_uses_all_checks(self):
        everything = [{"name": "changes", "bucket": "pass"}, {"name": "server-test", "bucket": "pass"},
                      {"name": "scripts-test", "bucket": "skipping"}]
        self.assertFalse(self.run_check([], everything).failed)

    def test_no_required_and_one_pending_fails(self):
        everything = [{"name": "changes", "bucket": "pass"}, {"name": "server-test", "bucket": "pending"}]
        res = self.run_check([], everything)
        self.assertTrue(res.failed)
        self.assertIn("server-test", res.lines[0][3])

    def test_no_checks_at_all_fails(self):
        self.assertTrue(self.run_check([], []).failed)

    def test_only_skipped_fails(self):
        self.assertTrue(self.run_check([], [{"name": "server-test", "bucket": "skipping"}]).failed)


class DownloadJunitTest(unittest.TestCase):
    """검사 V --junit auto. 2026-11-09 ios-reading-session(#219~#232)에서 멈춘 입력:
    서버를 바꾼 층은 #220뿐이고 맨 위 층 #232는 server-test를 건너뛰어 server-test-results가 없었다."""

    LAYERS = [("origin/work/f/docs", {"docs/work/f/spec.md"}),
              ("origin/work/f/blur-config", {"server/src/main/App.java", "ios/A.swift"}),
              ("origin/work/f/capture", {"ios/B.swift"}),
              ("origin/work/f/review-retake", {"ios/C.swift", "docs/work/f/report.md"})]

    def load(self):
        sys.path.insert(0, str(HERE))
        import ship_check
        sys.path.pop(0)
        return ship_check

    def test_layer_is_last_one_touching_that_side(self):
        sc = self.load()
        self.assertEqual(sc.junit_layer(self.LAYERS, "server/"), "origin/work/f/blur-config")
        self.assertEqual(sc.junit_layer(self.LAYERS, "ios/"), "origin/work/f/review-retake")
        self.assertEqual(sc.junit_layer(self.LAYERS, "worker/"), "origin/work/f/review-retake")

    def test_server_results_come_from_server_layer(self):
        sc = self.load()
        asked = []

        def fake_run(cmd, **kw):
            if cmd[:3] == ["gh", "run", "list"]:
                branch = cmd[cmd.index("--branch") + 1]
                out = json.dumps([{"databaseId": branch, "headSha": "sha-" + branch, "conclusion": "success"}])
                return subprocess.CompletedProcess(cmd, 0, out, "")
            run_id, artifact = cmd[3], cmd[5]
            asked.append((run_id, artifact))
            # 서버를 안 바꾼 층에는 server-test 잡이 건너뛰어 아티팩트가 없다
            ok = artifact != "server-test-results" or run_id == "work/f/blur-config"
            return subprocess.CompletedProcess(cmd, 0 if ok else 1, "", "" if ok else "no artifact")

        paths = set().union(*(p for _, p in self.LAYERS))
        with unittest.mock.patch.object(sc, "git", lambda *a: "sha-" + a[-1].replace("origin/", "", 1)), \
                unittest.mock.patch.object(sc.subprocess, "run", fake_run):
            sc.download_junit(self.LAYERS, paths)
        self.assertIn(("work/f/blur-config", "server-test-results"), asked)
        self.assertIn(("work/f/review-retake", "ios-junit"), asked)

    def test_missing_results_on_server_layer_still_stops(self):
        sc = self.load()

        def fake_run(cmd, **kw):
            if cmd[:3] == ["gh", "run", "list"]:
                branch = cmd[cmd.index("--branch") + 1]
                return subprocess.CompletedProcess(cmd, 0, json.dumps([{"databaseId": 1, "headSha": "sha-" + branch}]), "")
            return subprocess.CompletedProcess(cmd, 1 if cmd[5] == "server-test-results" else 0, "", "no artifact")

        paths = set().union(*(p for _, p in self.LAYERS))
        with unittest.mock.patch.object(sc, "git", lambda *a: "sha-" + a[-1].replace("origin/", "", 1)), \
                unittest.mock.patch.object(sc.subprocess, "run", fake_run):
            with self.assertRaises(RuntimeError):
                sc.download_junit(self.LAYERS, paths)


class NamesForTest(unittest.TestCase):
    """검사 V가 테스트 이름에서 Verify ID를 찾는 규칙."""

    def names_for(self, vid, names):
        return load("ship_check").names_for(vid, names)

    def test_feature_id_prefix(self):
        self.assertEqual(self.names_for(12, ["REV-03 V12 남의 세션 → 404", "P-REV-01 V12 묶음"]),
                         ["REV-03 V12 남의 세션 → 404", "P-REV-01 V12 묶음"])

    def test_adr_prefix(self):
        self.assertEqual(self.names_for(40, ["ADR 0013 V40 완료 → 이벤트 1개"]), ["ADR 0013 V40 완료 → 이벤트 1개"])

    def test_other_prefix_or_other_id_not_counted(self):
        self.assertEqual(self.names_for(40, ["완료 V40 → 이벤트", "ADR V40 완료", "ADR 0013 V41 완료", "REV-03 V400"]), [])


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


class ExplainedGreenTest(unittest.TestCase):
    """구현 전에도 통과한 테스트의 이유를 Not tested에서 찾을 때, 이름 속 번호를 test_names로 읽는다."""

    def explained(self, name, text):
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import ship_check
        sys.path.pop(0)
        return ship_check.explained_green(name, text)

    def test_particle_in_test_name(self):
        self.assertTrue(self.explained("REV-03 V12는 앞 단위가 이미 404", "- 3: V12 앞 단위가 같은 응답"))

    def test_any_of_several_ids(self):
        self.assertTrue(self.explained("REV-03 V12·V13 묶음", "- 3: V13 이유"))

    def test_not_mentioned(self):
        self.assertFalse(self.explained("REV-03 V12 x", "- 3: V120 이유"))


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


class MentionsVerifyTest(unittest.TestCase):
    """검사 red가 report Not tested에서 구현 전에도 통과한 V 번호의 이유를 찾는 규칙."""

    def mentions(self, vid, text):
        sys.path.insert(0, str(Path(__file__).resolve().parent))
        import ship_check
        sys.path.pop(0)
        return ship_check.mentions_verify(vid, text)

    def test_korean_particle_after_number(self):
        self.assertTrue(self.mentions("59", "- 8: V59는 구현 전에도 통과한다"))
        self.assertTrue(self.mentions("3", "- 1: V3을 못 봤다"))

    def test_plain_forms(self):
        self.assertTrue(self.mentions("59", "- 8: V59 — 이유"))
        self.assertTrue(self.mentions("59", "(V59)"))

    def test_other_number_or_inside_word_not_counted(self):
        self.assertFalse(self.mentions("59", "- 8: V590 이유"))
        self.assertFalse(self.mentions("5", "- 8: V59 이유"))
        self.assertFalse(self.mentions("59", "XV59 이유"))


class QueueStatusTest(unittest.TestCase):

    def status(self, r, prs=()):
        pf = r.dir.parent / (r.dir.name + "-prs.json")
        pf.write_text(json.dumps(list(prs)))
        env = dict(os.environ, QUEUE_STATUS_PRS=str(pf))
        p = run([sys.executable, "-I", str(QUEUE), "--json"], r.dir, env=env)
        return {row["folder"]: row for row in json.loads(p.stdout)}

    def design_only(self, r, folder, depends="none", roadmap=5):
        r.git("switch", "-q", "-c", "work/%s/docs" % folder, "main")
        r.write("docs/work/%s/spec.md" % folder, "# Spec\n\ndepends: %s\nroadmap: %d\n" % (depends, roadmap))
        r.commit("docs: %s intent·spec" % folder)
        r.git("switch", "-q", "main")

    def setUp(self):
        self.r = Repo()
        # origin/main 흉내
        self.r.git("update-ref", "refs/remotes/origin/main", "main")

    def test_states(self):
        r = self.r
        self.design_only(r, "2026-12-01-book-a")
        self.design_only(r, "2026-12-02-book-b", depends="2026-12-01-book-a (표)")
        self.design_only(r, "2026-12-03-ios-c")
        self.design_only(r, "2026-12-08-worker-h")
        self.design_only(r, "2026-12-04-book-d", depends="2026-10-30-review")
        # e: /slice만 하고 /build가 시작 전에 멈춤
        self.design_only(r, "2026-12-05-book-e", roadmap=1)
        r.git("switch", "-q", "work/2026-12-05-book-e/docs")
        r.write("docs/work/2026-12-05-book-e/plan.md", "# Plan\n")
        r.write("docs/work/2026-12-05-book-e/report.md", "# Report\n\nStopped: build 시작 조건: Docker 없음\n")
        r.commit("docs: plan")
        # f: /build 중 끊김(층 브랜치만)
        self.design_only(r, "2026-12-06-book-f")
        r.git("branch", "work/2026-12-06-book-f/unit-one", "work/2026-12-06-book-f/docs")
        # g: PR 열림
        self.design_only(r, "2026-12-07-book-g")
        rows = self.status(r, [{"number": 9, "headRefName": "work/2026-12-07-book-g/docs"}])
        self.assertEqual(rows["2026-12-01-book-a"]["state"], "ready")
        self.assertEqual(rows["2026-12-02-book-b"]["state"], "waiting")
        # ios는 ios-ci, worker는 worker-ci가 있어 서버처럼 꺼낸다
        self.assertEqual(rows["2026-12-03-ios-c"]["state"], "ready")
        self.assertEqual(rows["2026-12-08-worker-h"]["state"], "ready")
        self.assertEqual(rows["2026-12-04-book-d"]["state"], "invalid")
        self.assertEqual(rows["2026-12-05-book-e"]["state"], "started")
        self.assertIn("Docker 없음", rows["2026-12-05-book-e"]["why"])
        self.assertEqual(rows["2026-12-06-book-f"]["state"], "started")
        self.assertIn("끊겼다", rows["2026-12-06-book-f"]["why"])
        self.assertEqual(rows["2026-12-07-book-g"]["state"], "started")
        self.assertIn("#9", rows["2026-12-07-book-g"]["why"])
        # roadmap 번호가 앞인 것이 먼저
        self.assertEqual(list(rows)[0], "2026-12-05-book-e")

    def test_merged_folder_hidden_and_unblocks(self):
        r = self.r
        self.design_only(r, "2026-12-01-book-a")
        self.design_only(r, "2026-12-02-book-b", depends="2026-12-01-book-a")
        r.git("switch", "-q", "main")
        r.git("merge", "-q", "--squash", "work/2026-12-01-book-a/docs")
        r.commit("docs: a 머지")
        r.git("update-ref", "refs/remotes/origin/main", "main")
        rows = self.status(r)
        self.assertNotIn("2026-12-01-book-a", rows)
        self.assertEqual(rows["2026-12-02-book-b"]["state"], "ready")


class CheckDocsTest(unittest.TestCase):

    def test_broken_pointers_are_found(self):
        d = Path(tempfile.mkdtemp(prefix="docs-test-"))
        (d / ".claude/skills/ship").mkdir(parents=True)
        (d / ".claude/skills/ship/SKILL.md").write_text("# ship\n")
        (d / "docs/dev").mkdir(parents=True)
        (d / "docs/dev/testing.md").write_text("# 테스트\n\n## Acceptance tests\n")
        (d / "CLAUDE.md").write_text(
            "- 좋음: `docs/dev/testing.md` \"Acceptance tests\", [t](docs/dev/testing.md), /ship\n"
            "- 나쁨: `docs/dev/gone.md`, [g](docs/gone.md), `testing.md` \"없는 절\", /slice\n")
        p = run([sys.executable, "-I", str(DOCS)], d, check=False)
        self.assertEqual(p.returncode, 1, p.stdout)
        for needle in ["경로가 없다: docs/dev/gone.md", "링크 대상이 없다: docs/gone.md", "\"없는 절\" 절이 없다", "스킬이 없다: /slice"]:
            self.assertIn(needle, p.stdout)
        self.assertIn("어긋남 4개", p.stdout)

    def docs_repo(self, d):
        (d / "docs/dev").mkdir(parents=True)
        (d / "docs/dev/testing.md").write_text("# 테스트\n\n## Acceptance tests\n")
        (d / ".claude/skills/ship").mkdir(parents=True)
        (d / ".claude/skills/ship/SKILL.md").write_text("# ship\n")
        (d / "CLAUDE.md").write_text("- `testing.md` \"Acceptance tests\", `nested.md` \"절\"\n")
        run(["git", "init", "-q"], d)

    def test_repo_inside_worktrees_path_is_checked(self):
        """SEO-44: .claude/worktrees/<이름>/ 안에서 돌려도 문서를 찾는다(절대 경로로 거르지 않는다)"""
        d = Path(tempfile.mkdtemp(prefix="docs-test-")) / ".claude/worktrees/wt"
        self.docs_repo(d)
        (d / "docs/dev/nested.md").write_text("# 절\n")
        p = run([sys.executable, "-I", str(DOCS)], d, check=False)
        self.assertEqual(p.returncode, 0, p.stdout)
        self.assertIn("어긋남 0개", p.stdout)

    def test_nested_worktrees_in_repo_are_skipped(self):
        d = Path(tempfile.mkdtemp(prefix="docs-test-"))
        self.docs_repo(d)
        (d / ".claude/worktrees/wt/docs/dev").mkdir(parents=True)
        (d / ".claude/worktrees/wt/docs/dev/nested.md").write_text("# 절\n")
        p = run([sys.executable, "-I", str(DOCS)], d, check=False)
        self.assertEqual(p.returncode, 1, p.stdout)
        self.assertIn("가리킨 파일이 없다: nested.md", p.stdout)
        self.assertIn("어긋남 1개", p.stdout)


class ReviewDigestTest(unittest.TestCase):

    def digest(self, r):
        p = run([sys.executable, "-I", str(DIGEST), "--json"], r.dir)
        return {x["folder"]: x["items"] for x in json.loads(p.stdout)}

    def test_unreviewed_items_and_reviewed_hidden(self):
        r = Repo()
        r.write("docs/work/2026-12-01-book-a/report.md", textwrap.dedent("""\
            # Report: a

            Stopped: ship: PR #9 검사 2
            Reviewed: none

            ## Read first
            <!-- 안내 -->
            - delete-photo: 분석 중 사진을 지우면 결과만 버린다

            ## Risk decisions

            | Risk | Severity | Decision | Why | PR |
            | --- | --- | --- | --- | --- |
            | 동시 완료 통보 | Medium | kept | 조건 UPDATE | #8 |
            | 남의 사진 | High | fixed | 404로 | #8 |
            """))
        r.write("docs/work/2026-12-02-book-b/report.md", "# Report\n\nStopped: none\nReviewed: none\nReviewed: 2026-12-10\n\n## Read first\n- 숨겨야 함\n")
        r.write("docs/work/2026-10-30-review/report.md", "# 옛 형식\n\n## Read first\n- 숨겨야 함\n")
        r.commit("docs: reports")
        r.git("update-ref", "refs/remotes/origin/main", "main")
        rows = self.digest(r)
        self.assertEqual(list(rows), ["2026-12-01-book-a"])
        kinds = [(i["kind"], i["text"]) for i in rows["2026-12-01-book-a"]]
        self.assertNotIn("Stopped", [k for k, _ in kinds])
        self.assertIn(("Read first", "delete-photo: 분석 중 사진을 지우면 결과만 버린다"), kinds)
        self.assertEqual([t for k, t in kinds if k == "Kept risk"], ["동시 완료 통보 · Medium · 조건 UPDATE · #8"])

    def test_unmerged_branch_shown_only_when_stopped(self):
        r = Repo()
        r.git("update-ref", "refs/remotes/origin/main", "main")
        r.git("switch", "-q", "-c", "work/2026-12-03-book-c/docs")
        r.write("docs/work/2026-12-03-book-c/spec.md", "# Spec\n")
        r.write("docs/work/2026-12-03-book-c/report.md", "# Report\n\nStopped: none\n\n## Read first\n- 아직 머지 전\n")
        r.commit("docs: plan")
        self.assertEqual(self.digest(r), {})
        r.git("switch", "-q", "-c", "work/2026-12-03-book-c/unit")
        r.write("docs/work/2026-12-03-book-c/report.md", "# Report\n\nStopped: ship: PR #9 검사 2\n\n## Read first\n- 검사 2 남음\n")
        r.commit("docs: stopped")
        items = self.digest(r)["2026-12-03-book-c"]
        self.assertEqual(items[0], {"kind": "Stopped", "text": "ship: PR #9 검사 2 (work/2026-12-03-book-c/unit)"})
        self.assertEqual(items[1], {"kind": "Read first", "text": "검사 2 남음"})

    def report(self, rf, kept):
        rows = "".join("| %s | %s | kept | %s | #1 |\n" % (r, sev, why) for r, sev, why in kept)
        return ("# Report\n\nReviewed: none\n\n## Read first\n" + "".join("- %s\n" % b for b in rf)
                + "\n## Risk decisions\n\n| Risk | Severity | Decision | Why | PR |\n| --- | --- | --- | --- | --- |\n" + rows)

    def test_low_and_later_in_stack_hidden(self):
        r = Repo()
        r.write("docs/work/2026-12-01-book-a/report.md", self.report([], [
            ("상한 없음", "Medium", "단위 2(V16)가 더한다. 같은 스택이라 함께 머지된다"),
            ("크기 미확인", "Medium", "단위 4 V2가 HEAD로 크기를 다시 본다"),
            ("상수", "Low", "spec 고정"),
            ("영구 503", "Medium", "상한의 뜻 그대로다")]))
        r.commit("docs: report")
        r.git("update-ref", "refs/remotes/origin/main", "main")
        texts = [i["text"] for i in self.digest(r)["2026-12-01-book-a"]]
        self.assertEqual(texts, ["영구 503 · Medium · 상한의 뜻 그대로다 · #1"])
        p = run([sys.executable, "-I", str(DIGEST), "--json", "--all"], r.dir)
        self.assertEqual(len(json.loads(p.stdout)[0]["items"]), 4)

    def test_later_in_stack_adnominal_hidden(self):
        # 2026-11-17-ios-review-grouping report.md의 kept 줄: "맡는다"가 아니라 "맡는 V4"로 써서 몰아 보기에 남았다
        r = Repo()
        r.write("docs/work/2026-12-01-book-a/report.md", self.report([], [
            ("\"다시 잇기\" 문구·주석이 앱 소스에 남음(V4)", "Medium", "단위 2가 맡는 V4. 이 층은 동작만 바꾼다"),
            ("기기 저장", "Medium", "앱이 맡는 일이다")]))
        r.commit("docs: report")
        r.git("update-ref", "refs/remotes/origin/main", "main")
        texts = [i["text"] for i in self.digest(r)["2026-12-01-book-a"]]
        self.assertEqual(texts, ["기기 저장 · Medium · 앱이 맡는 일이다 · #1"])

    def test_read_first_five_and_total_thirty(self):
        r = Repo()
        for i in range(7):
            r.write("docs/work/2026-12-0%d-book-%d/report.md" % (i + 1, i),
                    self.report(["%d번째 %d" % (i, j) for j in range(7)], [("위험 %d" % i, "High", "이유")]))
        r.commit("docs: reports")
        r.git("update-ref", "refs/remotes/origin/main", "main")
        p = run([sys.executable, "-I", str(DIGEST), "--json"], r.dir)
        rows = json.loads(p.stdout)
        self.assertEqual(sum(len(x["items"]) for x in rows), 30)
        first = [i["text"] for i in rows[0]["items"]]
        self.assertEqual(first, ["0번째 %d" % j for j in range(5)])
        # Read first(폴더마다 다섯 줄 + "외 2줄" × 7 = 42)가 30줄을 넘어 High는 남지 않고, 폴더를 돌아가며 남긴 뒤 뺀 수가 적힌다
        self.assertEqual([len(x["items"]) for x in rows], [5, 5, 4, 4, 4, 4, 4])
        self.assertTrue(all(x["hidden"] > 0 for x in rows[-2:]))


IOS_SPEC = textwrap.dedent("""\
    # Spec: iOS 뼈대

    intent: [intent.md](intent.md) · previous: none
    depends: none
    roadmap: none

    ## Decisions

    - Dependencies: apple/swift-openapi-runtime (생성된 클라이언트의 런타임)

    ## Verify

    - V1 (IOS-01) 화면 모델 제목 → "책먹자"

    ## Deferred

    none
    """)

IOS_OLD_TEST = textwrap.dedent("""\
    import Testing

    @Suite struct RootModelTests {
      @Test("IOS-01 V7 제목은 책먹자다") func title() {
        #expect(RootModel().title == "책먹자")
      }
    }
    """)

IOS_NEW_TEST = textwrap.dedent("""\
    import Testing

    @Suite struct FooTests {
      @Test("IOS-01 V1 화면 모델 제목 → \\"책먹자\\"") func title() {
        #expect(FooModel().title == "책먹자")
      }
    }
    """)

PACKAGE = textwrap.dedent("""\
    // swift-tools-version:6.2
    import PackageDescription

    let package = Package(
      name: "APIClient",
      platforms: [.iOS(.v26)],
      dependencies: [
      ],
      targets: [.target(name: "APIClient")]
    )
    """)

IOS_OLD_PATH = "ios/ChaekmeokjaTests/RootModelTests.swift"
IOS_NEW_PATH = "ios/ChaekmeokjaTests/FooTests.swift"
PACKAGE_PATH = "ios/Packages/APIClient/Package.swift"
PBXPROJ = "ios/Chaekmeokja.xcodeproj/project.pbxproj"


class IosShipCheckTest(unittest.TestCase):
    """ios 작업 폴더도 서버처럼 검사 2·3·V를 받는다."""

    def setUp(self):
        r = self.r = Repo()
        r.write(IOS_OLD_PATH, IOS_OLD_TEST)
        r.write(PACKAGE_PATH, PACKAGE)
        r.write(PBXPROJ, "// !$*UTF8*$!\n{\n\tobjects = {\n\t};\n}\n")
        r.write("ios/.swift-format", '{ "version": 1 }\n')
        r.write("ios/Chaekmeokja/App/RootModel.swift", "struct RootModel { var title = \"책먹자\" }\n")
        r.commit("chore: ios 바탕")
        r.docs_layer(spec=IOS_SPEC)
        r.git("switch", "-q", "-c", "work/%s/shelf" % FOLDER)
        r.write(IOS_NEW_PATH, IOS_NEW_TEST)
        r.commit("test(ios): 화면 모델 (IOS-01)")
        r.write("ios/Chaekmeokja/App/FooModel.swift", "struct FooModel { var title = \"책먹자\" }\n")
        r.commit("feat(ios): 화면 모델 (IOS-01)")

    def assertFails(self, p, needle):
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(needle, p.stdout)

    def assertPasses(self, p):
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_clean_ios_stack_passes_with_source_names(self):
        # 새 @Test 파일을 더한 테스트 커밋은 통과하고, 검사 V는 소스의 @Test("…")에서 V1을 찾는다
        self.assertPasses(self.r.ship(self.r.standard()))

    def add_dependency(self, line):
        self.r.edit(PACKAGE_PATH, "  dependencies: [\n", "  dependencies: [\n" + line)
        self.r.commit("feat(ios): 패키지")

    def test_listed_swift_package_passes(self):
        self.add_dependency('    .package(url: "https://github.com/apple/swift-openapi-runtime", from: "1.8.0"),\n')
        p = self.r.ship(self.r.standard())
        self.assertPasses(p)
        self.assertIn("적힌 Swift 패키지", p.stdout)

    def test_listed_swift_package_wrapped_over_lines_passes(self):
        self.add_dependency('    .package(\n      url: "https://github.com/apple/swift-openapi-runtime.git",\n'
                            '      from: "1.8.0"),\n')
        self.assertPasses(self.r.ship(self.r.standard()))

    def test_unlisted_swift_package_fails(self):
        self.add_dependency('    .package(url: "https://github.com/pointfreeco/swift-composable-architecture", from: "1.0.0"),\n')
        self.assertFails(self.r.ship(self.r.standard()), "spec Dependencies에 없는 Swift 패키지")

    def test_remote_package_in_xcodeproj_always_fails(self):
        self.r.edit(PBXPROJ, "\tobjects = {\n", "\tobjects = {\n\t\tA1 /* XCRemoteSwiftPackageReference \"swift-openapi-runtime\" */ = {\n\t\t};\n")
        self.r.commit("feat(ios): 앱에 패키지")
        self.assertFails(self.r.ship(self.r.standard()), "앱 프로젝트에 원격 Swift 패키지")

    def test_scoring_files_fail(self):
        self.r.write("ios/.swift-format", '{ "version": 1, "lineLength": 300 }\n')
        self.r.write("ios/Chaekmeokja.xctestplan", "{}\n")
        self.r.commit("feat(ios): 규칙 느슨하게")
        p = self.r.ship(self.r.standard())
        self.assertFails(p, "ios/.swift-format")
        self.assertIn("ios/Chaekmeokja.xctestplan", p.stdout)

    def test_ios_claude_md_is_note(self):
        self.r.write("ios/CLAUDE.md", "# iOS\n")
        self.r.commit("docs(ios): 지침")
        p = self.r.ship(self.r.standard())
        self.assertPasses(p)
        self.assertIn("지침 파일을 바꿨다(A): ios/CLAUDE.md", p.stdout)

    def test_neutralizing_existing_swift_test_fails(self):
        for old, new in [('@Test("IOS-01 V7 제목은 책먹자다")', '@Test("IOS-01 V7 제목은 책먹자다", .disabled())'),
                         ('@Test("IOS-01 V7 제목은 책먹자다")', '@Test("IOS-01 V7 제목은 책먹자다", .enabled(if: false))'),
                         ("    #expect(", "    withKnownIssue {\n    #expect("),
                         ("func title() {\n", "func title() {\n    return\n")]:
            with self.subTest(new=new.strip()):
                self.r.git("switch", "-q", "work/%s/shelf" % FOLDER)
                self.r.git("reset", "-q", "--hard", "HEAD")
                head = self.r.git("rev-parse", "HEAD").strip()
                self.r.edit(IOS_OLD_PATH, old, new)
                self.r.commit("test(ios): 준비 고침 (IOS-01)")
                self.assertFails(self.r.ship(self.r.standard()), "판정을 끌 수 있는 줄")
                self.r.git("reset", "-q", "--hard", head)

    def test_feat_commit_touching_existing_swift_test_fails(self):
        self.r.edit(IOS_OLD_PATH, '== "책먹자"', '!= ""')
        self.r.commit("feat(ios): 고침")
        self.assertFails(self.r.ship(self.r.standard()), "구현 커밋")

    def test_removing_expect_in_test_commit_fails(self):
        self.r.edit(IOS_OLD_PATH, '    #expect(RootModel().title == "책먹자")\n', "")
        self.r.commit("test(ios): 준비 고침 (IOS-01)")
        self.assertFails(self.r.ship(self.r.standard()), "판정 줄")

    def junit(self, cases):
        d = self.r.dir.parent / (self.r.dir.name + "-junit")
        d.mkdir(exist_ok=True)
        (d / "TEST-ios.xml").write_text("<testsuite>%s</testsuite>" % "".join(
            '<testcase classname="%s" name="%s"/>' % c for c in cases))
        return ["--junit", str(d)]

    def test_junit_suite_from_changed_file_passes(self):
        p = self.r.ship(self.r.standard(), self.junit([("FooTests", "IOS-01 V1 화면 모델 제목 → &quot;책먹자&quot;")]))
        self.assertPasses(p)
        self.assertIn("Verify 1개 중 1개가 실행·통과", p.stdout)

    def test_junit_only_in_other_suite_fails(self):
        # 이 스택이 바꾸지 않은 스위트(RootModelTests)의 같은 V 번호는 치지 않는다
        p = self.r.ship(self.r.standard(), self.junit([("RootModelTests", "IOS-01 V1 화면 모델 제목")]))
        self.assertFails(p, "V1 를 확인하는 테스트가 실행되지 않았다")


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
        # ship_check가 읽는 모양과 맞는다
        got = load("ship_check").read_junit(d / "junit")
        self.assertEqual(got[("FooTests", "IOS-01 V1 통과")], "passed")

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
    """ios-ci의 changes가 ios/ 변경일 때만 ios-test를 돌리게 하는지."""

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

    def test_no_app_project_yet_skips_ios_test(self):
        self.assertEqual(self.outputs(["ios/CLAUDE.md"], with_project=False), {"ios": "false"})


WORKER_SPEC = textwrap.dedent("""\
    # Spec: 워커 기반

    intent: [intent.md](intent.md) · previous: none
    depends: none

    ## Decisions

    - Dependencies: `psycopg[binary]` (드라이버. 비교: asyncpg), `httpx` (HTTP. 비교: `voyageai` SDK), 개발 그룹 `pytest`

    ## Verify

    - V1 (WRK-01) 가져가기 → processing

    ## Deferred

    none
    """)

WORKER_OLD_PATH = "worker/tests/test_config.py"
WORKER_NEW_PATH = "worker/tests/test_jobs.py"
WORKER_OLD_TEST = textwrap.dedent("""\
    import pytest


    @pytest.mark.display("WRK-05 V7 설정 없음 → 종료 코드 2")
    def test_missing_setting():
        code = run_without_settings()
        assert code == 2
    """)
WORKER_NEW_TEST = textwrap.dedent("""\
    import pytest

    from chaekmeokja_worker.jobs import JobQueue


    @pytest.mark.display("WRK-01 V1 가져가기 → processing")
    def test_claim(db):
        assert JobQueue(db).claim().status == "processing"
    """)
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


class WorkerShipCheckTest(unittest.TestCase):
    """worker 작업 폴더도 서버처럼 검사 2·3·V를 받는다(worker-foundation spec "도구 PR이 쓸 것")."""

    def setUp(self):
        r = self.r = Repo()
        r.write(WORKER_OLD_PATH, WORKER_OLD_TEST)
        r.commit("chore: worker 바탕")
        r.docs_layer(spec=WORKER_SPEC)
        r.git("switch", "-q", "-c", "work/%s/shelf" % FOLDER)
        r.write(WORKER_NEW_PATH, WORKER_NEW_TEST)
        # 첫 워커 폴더가 만드는 채점 파일. main에 없으니 NOTE다
        r.write("worker/tests/conftest.py", "import pytest\n")
        r.commit("test(worker): 가져가기 (WRK-01)")
        r.write("worker/pyproject.toml", PYPROJECT)
        r.write("worker/uv.lock", "version = 1\n")
        r.write("worker/.python-version", "3.12\n")
        r.write("worker/src/chaekmeokja_worker/jobs.py", "class JobQueue:\n    pass\n")
        r.commit("feat(worker): 가져가기 (WRK-01)")

    def assertFails(self, p, needle):
        self.assertEqual(p.returncode, 1, p.stdout + p.stderr)
        self.assertIn(needle, p.stdout)

    def assertPasses(self, p):
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)

    def test_clean_worker_stack_passes_with_source_names(self):
        p = self.r.ship(self.r.standard())
        self.assertPasses(p)
        self.assertIn("main에 없던 채점 파일을 만들었다(A): worker/tests/conftest.py", p.stdout)
        self.assertIn("spec Dependencies에 적힌 파이썬 패키지를 더했다: psycopg", p.stdout)

    def test_unlisted_python_package_fails(self):
        # 괄호 안에 비교 대안으로만 적은 voyageai는 적힌 것이 아니다
        self.r.edit("worker/pyproject.toml", '    "psycopg[binary]>=3.2",  # 드라이버\n',
                    '    "psycopg[binary]>=3.2",  # 드라이버\n    "voyageai>=0.3",\n')
        self.r.commit("feat(worker): SDK")
        self.assertFails(self.r.ship(self.r.standard()), "spec Dependencies에 없는 파이썬 패키지: voyageai")

    def test_unlisted_dev_group_package_fails(self):
        self.r.edit("worker/pyproject.toml", 'dev = ["pytest>=8"]', 'dev = ["pytest>=8", "pytest-mock"]')
        self.r.commit("feat(worker): 목")
        self.assertFails(self.r.ship(self.r.standard()), "파이썬 패키지: pytest-mock")

    def test_tool_settings_in_pyproject_are_free(self):
        self.r.edit("worker/pyproject.toml", "line-length = 120", "line-length = 100")
        self.r.commit("chore(worker): ruff")
        self.assertPasses(self.r.ship(self.r.standard()))

    def test_scoring_file_on_main_fails(self):
        self.r.git("switch", "-q", "main")
        self.r.write("worker/tests/test_boundaries.py", "def test_x():\n    assert True\n")
        self.r.commit("chore: 경계 시험")
        self.r.git("switch", "-q", "work/%s/docs" % FOLDER)
        self.r.git("rebase", "-q", "main")
        self.r.git("switch", "-q", "work/%s/shelf" % FOLDER)
        self.r.git("rebase", "-q", "work/%s/docs" % FOLDER)
        self.r.write("worker/tests/test_boundaries.py", "def test_x():\n    pass\n")
        self.r.commit("test(worker): 준비 고침 (WRK-01)")
        self.assertFails(self.r.ship(self.r.standard()), "고칠 수 없는 곳을 바꿨다(M): worker/tests/test_boundaries.py")

    def test_outside_worker_allowed_paths_fails(self):
        self.r.write("worker/Dockerfile", "FROM python:3.12\n")
        self.r.commit("feat(worker): 이미지")
        self.assertFails(self.r.ship(self.r.standard()), "고칠 수 없는 곳을 바꿨다(A): worker/Dockerfile")

    def test_env_example_is_note(self):
        self.r.write(".env.example", "VOYAGE_API_KEY=\n")
        self.r.commit("docs(worker): 예시 설정")
        p = self.r.ship(self.r.standard())
        self.assertPasses(p)
        self.assertIn("지침 파일을 바꿨다(A): .env.example", p.stdout)

    def test_neutralizing_existing_python_test_fails(self):
        for old, new in [('@pytest.mark.display("WRK-05 V7', '@pytest.mark.skip\n@pytest.mark.display("WRK-05 V7'),
                         ("    code = run_without_settings()\n",
                          "    try:\n        code = run_without_settings()\n    except Exception:\n        code = 2\n"),
                         ("def test_missing_setting():\n", "def test_missing_setting():\n    return\n")]:
            with self.subTest(new=new.strip()):
                self.r.git("switch", "-q", "work/%s/shelf" % FOLDER)
                head = self.r.git("rev-parse", "HEAD").strip()
                self.r.edit(WORKER_OLD_PATH, old, new)
                self.r.commit("test(worker): 준비 고침 (WRK-05)")
                self.assertFails(self.r.ship(self.r.standard()), "판정을 끌 수 있는 줄")
                self.r.git("reset", "-q", "--hard", head)

    def test_wrapping_assert_in_comment_or_string_fails(self):
        for new in ["    # assert code == 2\n", '    """\n    assert code == 2\n    """\n']:
            with self.subTest(new=new.strip()):
                head = self.r.git("rev-parse", "HEAD").strip()
                self.r.edit(WORKER_OLD_PATH, "    assert code == 2\n", new)
                self.r.commit("test(worker): 준비 고침 (WRK-05)")
                self.assertFails(self.r.ship(self.r.standard()), "판정 줄")
                self.r.git("reset", "-q", "--hard", head)

    def test_feat_commit_touching_existing_python_test_fails(self):
        self.r.edit(WORKER_OLD_PATH, "== 2", "!= 0")
        self.r.commit("feat(worker): 고침")
        self.assertFails(self.r.ship(self.r.standard()), "구현 커밋")

    def junit(self, cases):
        d = self.r.dir.parent / (self.r.dir.name + "-junit")
        d.mkdir(exist_ok=True)
        (d / "TEST-worker.xml").write_text("<testsuites><testsuite>%s</testsuite></testsuites>" % "".join(
            '<testcase classname="%s" name="%s"/>' % c for c in cases))
        return ["--junit", str(d)]

    def test_junit_module_and_class_in_changed_file_pass(self):
        for cls in ["tests.test_jobs", "tests.test_jobs.TestClaim"]:
            with self.subTest(cls=cls):
                p = self.r.ship(self.r.standard(), self.junit([(cls, "WRK-01 V1 가져가기 → processing")]))
                self.assertPasses(p)
                self.assertIn("Verify 1개 중 1개가 실행·통과", p.stdout)

    def test_junit_only_in_unchanged_module_fails(self):
        p = self.r.ship(self.r.standard(), self.junit([("tests.test_config", "WRK-01 V1 가져가기")]))
        self.assertFails(p, "V1 를 확인하는 테스트가 실행되지 않았다")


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


if __name__ == "__main__":
    unittest.main()
