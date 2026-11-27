#!/usr/bin/env python3
"""pr_check.py 시험. GitHub API 대신 Fixture(JSON과 같은 dict)를 주고 검사마다 결과를 본다. gh·git·Docker를 쓰지 않는다.

실행: python3 -I scripts/test_pr_check.py -v
"""

import copy
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import pr_check  # noqa: E402

SERVER_TEST = "server/src/test/java/com/chaekmeokja/acceptance/shelf/ShelfTest.java"
SERVER_MAIN = "server/src/main/java/com/chaekmeokja/book/application/ShelfService.java"
MIG = "server/src/main/resources/db/migration/"
NEW_TEST_PATCH = (
    "@@ -0,0 +1,6 @@\n"
    "+class ShelfTest extends AcceptanceTest {\n"
    "+    @Test\n"
    "+    @DisplayName(\"내 책장 → 200\")\n"
    "+    void mine() { user.api().get().uri(\"/shelves\").exchange().expectStatus().isOk(); }\n"
    "+}\n")
BODY = ("Linear: Fixes SEO-1\n\n## Why\n\n책장.\n\n## Verification\n\n"
        "| Done when | 테스트 | 그 밖의 확인 |\n| --- | --- | --- |\n| 내 책장이 보인다 | `내 책장 → 200` | `./gradlew test` |\n")


def base():
    """통과하는 PR 하나: 테스트 커밋 → 구현 커밋, 새 테스트가 CI에서 통과"""
    return {
        "pr": {"number": 7, "title": "feat: 책장 보기 (SEO-1)", "body": BODY, "draft": False, "state": "open",
               "labels": [], "head": {"sha": "h" * 40, "ref": "feat/shelf"}, "base": {"sha": "b" * 40, "ref": "main"}},
        "files": [
            {"filename": SERVER_TEST, "status": "added", "patch": NEW_TEST_PATCH},
            {"filename": SERVER_MAIN, "status": "added", "patch": "@@ -0,0 +1 @@\n+class ShelfService {}\n"},
        ],
        "commits": [
            {"sha": "t" * 40, "subject": "test: 책장 인수 테스트 (SEO-1)", "parents": 1,
             "files": [{"filename": SERVER_TEST, "status": "added"}]},
            {"sha": "i" * 40, "subject": "feat: 책장 보기 (SEO-1)", "parents": 1,
             "files": [{"filename": SERVER_MAIN, "status": "added"}]},
        ],
        "base_migrations": ["V1__init.sql", "V9__review.sql"],
        "checks": [{"name": "server-test", "status": "completed", "conclusion": "success"},
                   {"name": "changes", "status": "completed", "conclusion": "success"},
                   {"name": "pr-check", "status": "in_progress", "conclusion": None}],
        "junit": [["com.chaekmeokja.acceptance.shelf.ShelfTest", "내 책장 → 200()", "passed"]],
    }


def run(data):
    src = pr_check.Fixture(data)
    res = pr_check.Result(quiet=True)
    need_label = pr_check.run_checks(src, res)
    return res, need_label


def lines(res, kind, check=None):
    return [m for k, c, m in res.lines if k == kind and (check is None or c == check)]


class PrCheckTest(unittest.TestCase):

    def assertPass(self, data):
        res, _ = run(data)
        self.assertEqual(res.verdict(), "success", res.lines)

    def assertFail(self, data, check):
        res, _ = run(data)
        self.assertEqual(res.verdict(), "failure", res.lines)
        self.assertTrue(lines(res, "FAIL", check), res.lines)
        return res

    def test_good_pr_passes(self):
        self.assertPass(base())

    # ── 제목 ──
    def test_title_without_number_passes(self):
        d = base()
        d["pr"]["title"] = "docs: 머지 규칙 고치기"
        self.assertPass(d)

    def test_title_old_scope_format_fails(self):
        d = base()
        d["pr"]["title"] = "feat(book): 책장 보기 (SEO-1)"
        self.assertFail(d, "title")

    def test_title_unknown_type_fails(self):
        for t in ("perf: 빠르게", "feat:붙여 씀", "feat: 책장 (LIB-01)", "Feat: 책장"):
            d = base()
            d["pr"]["title"] = t
            self.assertFail(d, "title")

    # ── block 게이트 ──
    def test_block_label_without_approval_fails(self):
        d = base()
        d["pr"]["labels"] = ["block"]
        self.assertFail(d, "block")

    def test_block_label_with_approval_passes(self):
        d = base()
        d["pr"]["labels"] = ["block", pr_check.APPROVED]
        self.assertPass(d)

    def test_block_path_adds_label_and_fails(self):
        for path in (".github/workflows/x.yml", ".claude/settings.json", "scripts/pr_check.py",
                     "server/build.gradle.kts", "worker/pyproject.toml", "ios/Packages/APIClient/Package.swift",
                     "ops/compose.yml", "ios/Config/Info.plist", "ios/Config/Chaekmeokja.entitlements",
                     "ios/Chaekmeokja/Resources/PrivacyInfo.xcprivacy", "docs/legal/privacy.md",
                     "server/src/main/java/com/chaekmeokja/auth/api/AuthController.java",
                     "ios/Packages/APIClient/Sources/APIClient/Auth/TokenStore.swift",
                     "server/src/main/java/com/chaekmeokja/user/application/AccountDeletionService.java",
                     "server/src/main/java/com/chaekmeokja/user/AccountPurging.java",
                     "ios/Chaekmeokja/Features/Push/PushRegistrar.swift", "ios/Chaekmeokja/App/AppDelegate.swift",
                     "ios/Chaekmeokja/Features/SignIn/SignInView.swift",
                     "server/src/test/java/com/chaekmeokja/ArchitectureRulesTest.java"):
            d = base()
            d["files"].append({"filename": path, "status": "modified", "patch": "@@ -1 +1 @@\n-a\n+b\n"})
            res, need_label = run(d)
            self.assertTrue(lines(res, "BLOCK"), path)
            self.assertTrue(need_label, path)
            self.assertTrue(lines(res, "FAIL", "block"), path)

    def test_site_pages_are_privacy_block(self):
        d = base()
        d["files"].append({"filename": "site/privacy.html", "status": "modified", "patch": "@@ -1 +1 @@\n-a\n+b\n"})
        res, need_label = run(d)
        self.assertTrue(lines(res, "BLOCK", "privacy"), res.lines)
        self.assertTrue(need_label)

    def test_block_path_with_approval_passes_without_new_label(self):
        d = base()
        d["pr"]["labels"] = [pr_check.APPROVED]
        d["files"].append({"filename": "scripts/x.py", "status": "added", "patch": "@@ -0,0 +1 @@\n+x\n"})
        res, need_label = run(d)
        self.assertTrue(need_label)  # 승인이 먼저 있어도 block 라벨은 붙여 남긴다
        self.assertEqual(res.verdict(), "success", res.lines)

    def test_ordinary_paths_are_not_blocked(self):
        d = base()
        d["files"].append({"filename": "ios/Chaekmeokja/Features/Library/LibraryView.swift", "status": "modified",
                           "patch": "@@ -1 +1 @@\n-a\n+b\n"})
        d["commits"][1]["files"].append({"filename": "ios/Chaekmeokja/Features/Library/LibraryView.swift",
                                         "status": "modified"})
        res, need_label = run(d)
        self.assertFalse(lines(res, "BLOCK"), res.lines)
        self.assertFalse(need_label)

    # ── 마이그레이션 ──
    def mig(self, name, sql, status="added"):
        d = base()
        d["files"].append({"filename": MIG + name, "status": status,
                           "patch": "@@ -0,0 +1 @@\n" + "".join("+%s\n" % l for l in sql.splitlines())})
        return d

    def test_new_table_migration_passes(self):
        self.assertPass(self.mig("V10__shelf.sql", "create table shelf (id bigint, book_id bigint "
                                                   "references books(id) on delete cascade on update cascade);"))

    def test_existing_migration_changed_fails(self):
        self.assertFail(self.mig("V9__review.sql", "create table x (id int);", status="modified"), "migration")

    def test_migration_number_not_after_main_fails(self):
        self.assertFail(self.mig("V9__again.sql", "create table x (id int);"), "migration")

    def test_migration_bad_name_fails(self):
        self.assertFail(self.mig("V10_shelf.sql", "create table x (id int);"), "migration")

    def test_destructive_migration_is_block(self):
        for sql in ("alter table books drop column title;", "ALTER TABLE a RENAME TO b;",
                    "alter table a alter column x type text;", "alter table a alter column x set not null;",
                    "update books set title = '';", "delete from books;", "truncate books;"):
            res, need_label = run(self.mig("V10__x.sql", sql))
            self.assertTrue(lines(res, "BLOCK", "schema-change"), sql)

    def test_comment_in_migration_is_not_block(self):
        res, _ = run(self.mig("V10__x.sql", "-- drop table books 는 하지 않는다\ncreate table x (id int);"))
        self.assertFalse(lines(res, "BLOCK", "schema-change"), res.lines)

    # ── openapi ──
    def api(self, patch):
        d = base()
        d["files"].append({"filename": "server/openapi.yaml", "status": "modified", "patch": patch})
        return run(d)

    def test_openapi_field_removed_is_block(self):
        res, _ = self.api("@@ -10,3 +10,2 @@\n   properties:\n-    title:\n-      type: string\n")
        self.assertTrue(lines(res, "BLOCK", "api-contract"), res.lines)

    def test_openapi_type_changed_is_block(self):
        res, _ = self.api("@@ -10,2 +10,2 @@\n     title:\n-      type: string\n+      type: integer\n")
        self.assertTrue(lines(res, "BLOCK", "api-contract"), res.lines)

    def test_openapi_required_added_is_block(self):
        res, _ = self.api("@@ -10,2 +10,3 @@\n       required:\n       - id\n+      - title\n")
        self.assertTrue(lines(res, "BLOCK", "api-contract"), res.lines)

    def test_openapi_new_delete_is_block(self):
        res, _ = self.api("@@ -10,1 +10,3 @@\n   /books/{id}:\n+    delete:\n+      operationId: deleteBook\n")
        self.assertTrue(lines(res, "BLOCK", "account-delete"), res.lines)

    def test_openapi_added_field_and_description_change_is_not_block(self):
        res, _ = self.api("@@ -10,3 +10,5 @@\n   properties:\n-      description: 옛 설명\n+      description: 새 설명\n"
                          "+    subtitle:\n+      type: string\n")
        self.assertFalse(lines(res, "BLOCK"), res.lines)

    # ── 테스트 약화 ──
    def weaken(self, patch, status="modified",
               old="server/src/test/java/com/chaekmeokja/acceptance/book/BookTest.java"):
        d = base()
        d["files"].append({"filename": old, "status": status, "patch": patch})
        d["commits"][0]["files"].append({"filename": old, "status": status})
        return run(d)

    def test_judgment_line_removed_is_block(self):
        res, _ = self.weaken("@@ -5,2 +5,1 @@\n     void a() {\n-        expectError(r, 404, \"NOT_FOUND\");\n")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_judgment_line_changed_is_block(self):
        res, _ = self.weaken("@@ -5,1 +5,1 @@\n-        .expectStatus().isNotFound();\n+        .expectStatus().isOk();\n")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_judgment_line_commented_out_is_block(self):
        res, _ = self.weaken("@@ -5,1 +5,1 @@\n-        assertThat(x).isTrue();\n+        // assertThat(x).isTrue();\n")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_neutralizing_line_added_is_block(self):
        res, _ = self.weaken("@@ -5,1 +5,2 @@\n     @Test\n+    @Disabled\n")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_bare_return_added_in_python_test_is_block(self):
        res, _ = self.weaken("@@ -5,1 +5,2 @@\n     result = pick(page)\n+    return\n",
                             old="worker/tests/test_marks.py")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_bare_return_with_comment_added_in_swift_test_is_block(self):
        res, _ = self.weaken("@@ -5,1 +5,2 @@\n     let r = make()\n+        return // 잠깐\n",
                             old="ios/ChaekmeokjaTests/ReviewPageErrorTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_return_with_value_added_is_not_block(self):
        res, _ = self.weaken("@@ -5,1 +5,2 @@\n     def fake():\n+        return []\n",
                             old="worker/tests/conftest.py")
        self.assertFalse(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_merged_test_file_removed_is_block(self):
        res, _ = self.weaken(None, status="removed")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_adding_a_test_to_merged_file_is_not_block(self):
        res, _ = self.weaken("@@ -5,1 +5,4 @@\n     }\n+    @Test\n+    void b() { assertThat(1).isEqualTo(1); }\n+\n")
        self.assertFalse(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_moved_judgment_line_is_not_block(self):
        res, _ = self.weaken("@@ -5,3 +5,3 @@\n-        assertThat(x).isTrue();\n         var y = 1;\n"
                             "+        assertThat(x).isTrue();\n")
        self.assertFalse(lines(res, "BLOCK", "test-weakening"), res.lines)

    # ── 커밋 순서 ──
    def test_impl_commit_before_test_commit_fails(self):
        d = base()
        d["commits"].reverse()
        self.assertFail(d, "commits")

    def test_test_commit_touching_impl_fails(self):
        d = base()
        d["commits"][0]["files"].append({"filename": SERVER_MAIN, "status": "added"})
        self.assertFail(d, "commits")

    def test_impl_commit_touching_tests_fails(self):
        d = base()
        d["commits"][1]["files"].append({"filename": SERVER_TEST, "status": "modified"})
        self.assertFail(d, "commits")

    def test_tests_without_test_commit_fails(self):
        d = base()
        d["commits"] = [{"sha": "x" * 40, "subject": "feat: 책장 (SEO-1)", "parents": 1,
                         "files": [{"filename": SERVER_TEST, "status": "added"},
                                   {"filename": SERVER_MAIN, "status": "added"}]}]
        self.assertFail(d, "commits")

    def test_merge_commit_from_main_is_ignored(self):
        d = base()
        d["commits"].insert(0, {"sha": "m" * 40, "subject": "Merge branch 'main' into feat/shelf", "parents": 2,
                                "files": []})
        self.assertPass(d)

    def test_review_fix_test_commit_after_impl_passes(self):
        d = base()
        d["commits"].append({"sha": "r" * 40, "subject": "test: 리뷰 반영", "parents": 1,
                             "files": [{"filename": SERVER_TEST, "status": "modified"}]})
        self.assertPass(d)

    # ── Verification ──
    def test_missing_verification_section_fails(self):
        d = base()
        d["pr"]["body"] = "## Why\n\n책장.\n"
        self.assertFail(d, "verification")

    def test_verification_without_test_column_fails(self):
        d = base()
        d["pr"]["body"] = BODY.replace("| Done when | 테스트 | 그 밖의 확인 |", "| Done when | 확인 | 메모 |")
        self.assertFail(d, "verification")

    def test_backticks_outside_test_column_are_not_names(self):
        """PR #457에서 멈춘 입력: 확인 칸의 파일 경로를 테스트 이름으로 읽었다"""
        d = base()
        d["pr"]["body"] = BODY + "| hook이 막는다 | | `.claude/hooks/guard-gates.test.sh` (scripts-test) |\n"
        self.assertPass(d)

    def test_verification_name_not_new_fails(self):
        d = base()
        d["pr"]["body"] = BODY.replace("`내 책장 → 200`", "`있던 테스트 → 200`")
        d["junit"].append(["x.Old", "있던 테스트 → 200", "passed"])
        self.assertFail(d, "verification")

    def test_verification_test_failed_in_ci_fails(self):
        d = base()
        d["junit"] = [["com.chaekmeokja.acceptance.shelf.ShelfTest", "내 책장 → 200()", "failed"]]
        self.assertFail(d, "verification")

    def test_verification_test_not_run_fails(self):
        d = base()
        d["junit"] = []
        self.assertFail(d, "verification")

    def test_verification_test_skipped_fails(self):
        d = base()
        d["junit"] = [["com.chaekmeokja.acceptance.shelf.ShelfTest", "내 책장 → 200", "skipped"]]
        self.assertFail(d, "verification")

    def test_missing_junit_artifact_fails(self):
        d = base()
        d["junit_missing"] = ["server/"]
        self.assertFail(d, "verification")

    def test_screenshot_row_is_note(self):
        d = base()
        d["pr"]["body"] = BODY + "| 화면이 맞다 | | 스크린샷: Linear 이슈, `-screen library` |\n"
        res, _ = run(d)
        self.assertEqual(res.verdict(), "success", res.lines)
        self.assertTrue(lines(res, "NOTE", "verification"))

    def test_renamed_test_name_is_not_new(self):
        d = base()
        d["files"][0] = {"filename": SERVER_TEST, "status": "modified",
                         "patch": "@@ -3,1 +3,1 @@\n-    @DisplayName(\"내 책장 → 200\")\n+    @DisplayName(\"내 책장 → 200\") \n"}
        d["commits"][0]["files"][0]["status"] = "modified"
        self.assertFail(d, "verification")

    def test_swift_and_pytest_names_are_read(self):
        d = base()
        d["files"] = [
            {"filename": "ios/ChaekmeokjaTests/ShelfTests.swift", "status": "added",
             "patch": "@@ -0,0 +1 @@\n+    @Test(\"책장 화면 → 제목\") func title() { #expect(true) }\n"},
            {"filename": "worker/tests/test_shelf.py", "status": "added",
             "patch": "@@ -0,0 +1 @@\n+@pytest.mark.display(\"책장 작업 → 끝\")\n"},
        ]
        d["commits"] = [{"sha": "t" * 40, "subject": "test: 책장", "parents": 1,
                         "files": [{"filename": f["filename"], "status": "added"} for f in d["files"]]}]
        d["pr"]["body"] = BODY.replace("`내 책장 → 200`", "`책장 화면 → 제목` `책장 작업 → 끝`")
        d["junit"] = [["ShelfTests", "책장 화면 → 제목", "passed"], ["tests.test_shelf", "책장 작업 → 끝", "passed"]]
        self.assertPass(d)

    # ── 다른 CI ──
    def test_running_ci_waits(self):
        d = base()
        d["checks"][0] = {"name": "server-test", "status": "in_progress", "conclusion": None}
        res, _ = run(d)
        self.assertEqual(res.verdict(), "pending", res.lines)

    def test_failed_ci_fails(self):
        d = base()
        d["checks"][0] = {"name": "server-test", "status": "completed", "conclusion": "failure"}
        self.assertFail(d, "ci")

    def test_cancelled_ci_waits(self):
        """PR #458에서 멈춘 입력: 본문을 고쳐 다시 돈 CI의 앞 실행이 취소로 남아 실패로 셌다"""
        d = base()
        d["checks"][0] = {"name": "server-ci / server-test", "status": "completed", "conclusion": "cancelled"}
        res, _ = run(d)
        self.assertEqual(res.verdict(), "pending", res.lines)

    def test_fail_wins_over_wait(self):
        d = base()
        d["checks"][0] = {"name": "server-test", "status": "queued", "conclusion": None}
        d["pr"]["title"] = "bad title"
        self.assertFail(d, "title")


class MainTest(unittest.TestCase):
    """명령으로 돌렸을 때: 종료 코드, --apply로 라벨·상태, --merge 조건"""

    def main(self, data, *flags):
        f = Path(tempfile.mkdtemp()) / "fx.json"
        f.write_text(json.dumps(data, ensure_ascii=False))
        p = subprocess.run([sys.executable, "-I", str(HERE / "pr_check.py"), "--fixture", str(f)] + list(flags),
                           capture_output=True, text=True)
        return p

    def test_exit_codes(self):
        self.assertEqual(self.main(base()).returncode, 0)
        d = base()
        d["pr"]["title"] = "x"
        self.assertEqual(self.main(d).returncode, 1)
        d = base()
        d["checks"][0]["status"] = "queued"
        self.assertEqual(self.main(d).returncode, 3)

    def test_work_branch_is_checked_like_others(self):
        d = base()
        d["pr"]["head"]["ref"] = "work/2026-12-01-x/api"
        d["pr"]["title"] = "feat(book): 옛 형식"
        p = self.main(d)
        self.assertEqual(p.returncode, 1, p.stdout)

    def test_apply_and_merge_use_source(self):
        d = base()
        d["files"].append({"filename": "scripts/x.py", "status": "added", "patch": "@@ -0,0 +1 @@\n+x\n"})
        src = pr_check.Fixture(copy.deepcopy(d))
        orig = pr_check.Fixture
        pr_check.Fixture = lambda data: src
        try:
            f = Path(tempfile.mkdtemp()) / "fx.json"
            f.write_text(json.dumps(d))
            code = pr_check.main(["--fixture", str(f), "--apply", "--merge"])
        finally:
            pr_check.Fixture = orig
        self.assertEqual(code, 1)
        self.assertEqual(src.labels_added, ["block"])
        self.assertEqual(src.statuses[0][0], "failure")
        self.assertFalse(src.merged)

    def run_merge(self, mutate):
        d = base()
        mutate(d)
        src = pr_check.Fixture(copy.deepcopy(d))
        orig = pr_check.Fixture
        pr_check.Fixture = lambda data: src
        try:
            f = Path(tempfile.mkdtemp()) / "fx.json"
            f.write_text(json.dumps(d))
            pr_check.main(["--fixture", str(f), "--merge"])
        finally:
            pr_check.Fixture = orig
        return src.merged

    def test_merge_only_ready_pr_on_main(self):
        self.assertTrue(self.run_merge(lambda d: None))
        self.assertFalse(self.run_merge(lambda d: d["pr"].update(draft=True)))
        self.assertFalse(self.run_merge(lambda d: d["pr"]["base"].update(ref="feat/other")))
        self.assertFalse(self.run_merge(lambda d: d["checks"][0].update(status="queued")))
        self.assertFalse(self.run_merge(lambda d: d["pr"].update(labels=["block"])))


class HookTest(unittest.TestCase):
    """.claude/hooks의 셸 시험을 같이 돌린다(CI의 scripts-test가 이 파일을 돌린다)"""

    def test_hooks(self):
        for name in ("guard-gates.test.sh", "protect-files.test.sh"):
            p = subprocess.run(["bash", str(HERE.parent / ".claude" / "hooks" / name)], capture_output=True, text=True)
            self.assertEqual(p.returncode, 0, p.stdout + p.stderr)


if __name__ == "__main__":
    unittest.main()
