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
import unittest.mock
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

    def test_swift_expect_line_changed_is_block(self):
        """PR #523(SEO-228)에서 승인 없이 머지된 입력: 머지된 Swift 테스트의 `#expect` 기대값을 고쳤는데 block이 없었다"""
        res, _ = self.weaken(
            "@@ -16,1 +16,1 @@\n"
            "-        #expect(harness.model.chipText(for: Self.review(remaining: 2)) == \"2장 보기\")\n"
            "+        #expect(harness.model.chipText(for: Self.review(remaining: 2)) == \"사진 2장 보기\")\n",
            old="ios/ChaekmeokjaTests/LibraryPendingChipTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_swift_expect_line_replaced_is_block(self):
        """PR #523(SEO-228)에서 승인 없이 머지된 입력: `#expect`가 세는 대상을 다른 글자로 바꿨는데 block이 없었다"""
        res, _ = self.weaken(
            "@@ -23,2 +23,1 @@\n"
            "-        let chevron = \"\\\"chevron.up\\\" : \\\"chevron.down\\\"\"\n"
            "-        #expect(Self.count(of: chevron, in: library) >= 1)\n"
            "+        #expect(Self.count(of: \"DSDisclosureRow(\", in: library) >= 1)\n",
            old="ios/ChaekmeokjaTests/DisclosureTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_swift_require_line_changed_is_block(self):
        """`#require`로 시작하는 줄(감싼 `try` 다음 줄)도 Swift 판정 줄이다"""
        res, _ = self.weaken(
            "@@ -30,2 +30,2 @@\n"
            "         let row = try\n"
            "-            #require(harness.model.rows.first { $0.id == \"h_1\" })\n"
            "+            #require(harness.model.rows.first)\n",
            old="ios/ChaekmeokjaTests/ReviewPageErrorTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_hash_comment_lines_are_still_comments(self):
        """대조군: Python·셸의 `#` 주석 줄과 Swift의 `//` 주석 줄은 지워도 판정 줄이 아니다"""
        for old, patch in (
                ("worker/tests/test_marks.py",
                 "@@ -5,2 +5,1 @@\n     result = pick(page)\n-    # assert x == 1\n"),
                ("worker/tests/fixtures/run_marks.sh",
                 "@@ -3,2 +3,1 @@\n curl -s localhost:8080/health\n-# expect 200\n"),
                ("ios/ChaekmeokjaTests/LibraryPendingChipTests.swift",
                 "@@ -18,2 +18,1 @@\n         let harness = Self.harness()\n"
                 "-        // #expect(harness.model.chipText(for: Self.review(remaining: 2)) == \"2장 보기\")\n")):
            res, _ = self.weaken(patch, old=old)
            self.assertFalse(lines(res, "BLOCK", "test-weakening"), (old, res.lines))

    def test_swift_expect_line_added_is_not_block(self):
        """대조군: 머지된 Swift 테스트에 `#expect` 줄을 더하기만 하면 block이 아니다"""
        res, _ = self.weaken(
            "@@ -16,1 +16,2 @@\n"
            "         #expect(harness.model.chipText(for: Self.review(remaining: 2)) == \"사진 2장 보기\")\n"
            "+        #expect(harness.model.chipText(for: Self.review(remaining: 3)) == \"사진 3장 보기\")\n",
            old="ios/ChaekmeokjaTests/LibraryPendingChipTests.swift")
        self.assertFalse(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_merged_row_expectation_changed_is_block(self):
        """PR #496(SEO-179)에서 승인 없이 머지된 입력: 머지된 기대값 표의 `Row(…)` 줄에 인자를 더했는데 block이 없었다"""
        res, _ = self.weaken(
            "@@ -140,1 +140,1 @@\n"
            "-        Row(\"Agreement/AgreementView.swift\", \"이용약관에 동의해요\", \"agreement.agreeTerms\"),\n"
            "+        Row(\"Agreement/AgreementView.swift\", \"이용약관에 동의해요\", \"agreement.agreeTerms\", ko: \"이용약관 동의\"),\n",
            old="ios/ChaekmeokjaTests/CopyCatalogMoveTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_merged_row_expectation_removed_is_block(self):
        """머지된 기대값 표에서 `Row(…)` 줄을 지워도 block이다"""
        res, _ = self.weaken(
            "@@ -139,3 +139,2 @@\n"
            "         Row(\"AccountDelete/DeleteReasonView.swift\", \"지우기\", \"accountDelete.confirmDelete\"),\n"
            "-        Row(\"Agreement/AgreementView.swift\", \"이용약관에 동의해요\", \"agreement.agreeTerms\"),\n"
            "         Row(\"ActionDetail/ActionDetailEditSheet.swift\", \"해보기 고치기\", \"actionDetail.edit\"),\n",
            old="ios/ChaekmeokjaTests/CopyCatalogMoveTests.swift")
        self.assertTrue(lines(res, "BLOCK", "test-weakening"), res.lines)

    def test_new_row_line_added_is_not_block(self):
        """대조군: 머지된 기대값 표에 새 `Row(…)` 줄을 더하기만 하면 block이 아니다"""
        res, _ = self.weaken(
            "@@ -140,1 +140,2 @@\n"
            "         Row(\"Agreement/AgreementView.swift\", \"이용약관에 동의해요\", \"agreement.agreeTerms\"),\n"
            "+        Row(\"Agreement/AgreementView.swift\", \"개인정보 처리방침에 동의해요\", \"agreement.agreePrivacy\"),\n",
            old="ios/ChaekmeokjaTests/CopyCatalogMoveTests.swift")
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


FEEL_TEST = "server/src/test/java/com/chaekmeokja/acceptance/highlightmysentences/FeelEdgeTest.java"
FEEL_MAIN = "server/src/main/java/com/chaekmeokja/highlight/application/FeelService.java"
# 소스 글자는 `(\\u0000)`(백슬래시 둘). JUnit 결과와 test_names가 읽는 이름은 `(\u0000)`(백슬래시 하나 + u0000)
FEEL_V20 = ("FEEL V20 memo에 NUL 문자(\\u0000)가 든 PUT → 422 VALIDATION_FAILED, details.fields.memo, "
            "있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200")
FEEL_TEST_HUNK = (
    "@@ -40,0 +41,5 @@ class FeelEdgeTest extends AcceptanceTest {\n"
    "+\n"
    "+\t@Test\n"
    "+\t@DisplayName(\"FEEL V20 memo에 NUL 문자(\\\\u0000)가 든 PUT → 422 VALIDATION_FAILED, details.fields.memo, "
    "있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200\")\n"
    "+\tvoid nulMemo() { expectError(r, 422, \"VALIDATION_FAILED\"); }\n"
    "+\n")
# GitHub API의 pulls/<n>/files JSON patch는 같은 줄의 `(\\u0000)`을 `(\\^@)`로 바꿔 준다(PR #506에서 본 값)
FEEL_TEST_JSON_PATCH = (
    "@@ -40,0 +41,5 @@ class FeelEdgeTest extends AcceptanceTest {\n"
    "+\n"
    "+\t@Test\n"
    "+\t@DisplayName(\"FEEL V20 memo에 NUL 문자(\\\\^@)가 든 PUT → 422 VALIDATION_FAILED, details.fields.memo, "
    "있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200\")\n"
    "+\tvoid nulMemo() { expectError(r, 422, \"VALIDATION_FAILED\"); }\n"
    "+")
FEEL_MAIN_HUNK = "@@ -0,0 +1 @@\n+class FeelService {}\n"
# 원문 diff(Accept: application/vnd.github.diff). git처럼 경로 순서라 main 파일이 먼저다
FEEL_RAW_DIFF = (
    "diff --git a/%s b/%s\n" % (FEEL_MAIN, FEEL_MAIN)
    + "new file mode 100644\nindex 0000000..9a8b7c6\n--- /dev/null\n+++ b/%s\n" % FEEL_MAIN
    + FEEL_MAIN_HUNK
    + "diff --git a/%s b/%s\n" % (FEEL_TEST, FEEL_TEST)
    + "index 1a2b3c4..5d6e7f8 100644\n--- a/%s\n+++ b/%s\n" % (FEEL_TEST, FEEL_TEST)
    + FEEL_TEST_HUNK)
FEEL_JSON_FILES = [
    {"filename": FEEL_TEST, "status": "modified", "patch": FEEL_TEST_JSON_PATCH, "previous_filename": None},
    {"filename": FEEL_MAIN, "status": "added", "patch": FEEL_MAIN_HUNK.rstrip("\n"), "previous_filename": None},
]
DIFF_ACCEPT = "Accept: application/vnd.github.diff"


# GitHub가 PR 본문·제목에서 같은 이름을 바꿔 주는 꼴: `\u0000` → `\^@`(PR #525 본문을 API로 고쳐 읽어 본 값)
FEEL_V20_IN_BODY = ("FEEL V20 memo에 NUL 문자(\\^@)가 든 PUT → 422 VALIDATION_FAILED, details.fields.memo, "
                    "있던 감상 그대로(500 아님) / 대조: 같은 문장에 NUL 없는 memo → 200")


class GitHubFilesTest(unittest.TestCase):
    """GitHub.files()가 patch를 원문 diff에서 읽는지. gh는 가짜로 바꿔 끼운다(네트워크 없음)"""

    def files(self, diff_fails=False):
        calls = []

        def fake(*args, check=True, input_text=None):
            calls.append(args)
            if DIFF_ACCEPT in args:
                if diff_fails:
                    raise RuntimeError("gh api repos/o/r/pulls/7: HTTP 406: diff is too large")
                return FEEL_RAW_DIFF
            return "".join(json.dumps(f, ensure_ascii=False) + "\n" for f in FEEL_JSON_FILES)

        with unittest.mock.patch.object(pr_check, "gh", fake):
            files = pr_check.GitHub("o/r", 7).files()
        return files, calls

    def test_nul_escape_name_is_found_from_raw_diff(self):
        """PR #506(SEO-206)에서 표에서 뺀 입력: 이름에 `\\u0000`이 든 FEEL V20을 pr-check가 찾지 못했다.
        JSON patch는 `(\\^@)`로 바뀌어 오고, 원문 diff에는 소스 글자 그대로 있다"""
        files, calls = self.files()
        self.assertTrue([a for a in calls if DIFF_ACCEPT in a and "repos/o/r/pulls/7" in a], calls)
        by_name = {f["filename"]: f for f in files}
        self.assertEqual(by_name[FEEL_TEST]["patch"].rstrip("\n"), FEEL_TEST_HUNK.rstrip("\n"))
        self.assertEqual(by_name[FEEL_MAIN]["patch"].rstrip("\n"), FEEL_MAIN_HUNK.rstrip("\n"))

        d = base()
        d["files"] = files
        d["commits"] = [
            {"sha": "t" * 40, "subject": "test: 감상 NUL 인수 테스트 (SEO-206)", "parents": 1,
             "files": [{"filename": FEEL_TEST, "status": "modified"}]},
            {"sha": "i" * 40, "subject": "feat: 감상 NUL 거절 (SEO-206)", "parents": 1,
             "files": [{"filename": FEEL_MAIN, "status": "added"}]},
        ]
        d["pr"]["body"] = BODY.replace("| 내 책장이 보인다 | `내 책장 → 200` |",
                                       "| NUL memo는 422 | `%s` |" % FEEL_V20)
        d["junit"] = [["com.chaekmeokja.acceptance.highlightmysentences.FeelEdgeTest", FEEL_V20, "passed"]]
        res, _ = run(d)
        self.assertEqual(lines(res, "FAIL", "verification"), [], res.lines)
        self.assertEqual(res.verdict(), "success", res.lines)

    def test_raw_diff_failure_keeps_json_patch(self):
        """대조군: 원문 diff 요청이 실패하면(diff가 너무 큰 PR 등) 멈추지 않고 JSON patch를 그대로 쓴다"""
        files, _ = self.files(diff_fails=True)
        by_name = {f["filename"]: f for f in files}
        self.assertEqual(by_name[FEEL_TEST]["patch"], FEEL_TEST_JSON_PATCH)
        self.assertEqual(by_name[FEEL_MAIN]["patch"], FEEL_MAIN_HUNK.rstrip("\n"))
        d = base()
        d["files"] = files
        run(d)


    def feel_pr(self, body_name):
        r"""원문 diff로 읽은 files + 본문 Verification 표의 이름 하나 + JUnit은 소스 글자(`\u0000`) 꼴로 passed"""
        files, _ = self.files()
        d = base()
        d["files"] = files
        d["commits"] = [
            {"sha": "t" * 40, "subject": "test: 감상 NUL 인수 테스트 (SEO-206)", "parents": 1,
             "files": [{"filename": FEEL_TEST, "status": "modified"}]},
            {"sha": "i" * 40, "subject": "feat: 감상 NUL 거절 (SEO-206)", "parents": 1,
             "files": [{"filename": FEEL_MAIN, "status": "added"}]},
        ]
        d["pr"]["body"] = BODY.replace("| 내 책장이 보인다 | `내 책장 → 200` |",
                                       "| NUL memo는 422 | `%s` |" % body_name)
        d["junit"] = [["com.chaekmeokja.acceptance.highlightmysentences.FeelEdgeTest", FEEL_V20, "passed"]]
        return run(d)

    def test_body_name_as_github_gives_it_is_found(self):
        r"""PR #525 pr-check 로그에서 본 입력: GitHub가 본문의 `\u0000`을 `\^@`로 바꿔 줘 표의 이름이
        더한 테스트(원문 diff, `\u0000`)·JUnit 이름(`\u0000`)과 어긋났다
        (`NOTE verification 테스트 없이 확인한 줄(사람이 본다)`)"""
        res, _ = self.feel_pr(FEEL_V20_IN_BODY)
        self.assertEqual(lines(res, "FAIL", "verification"), [], res.lines)
        self.assertEqual(res.verdict(), "success", res.lines)

    def test_body_name_with_other_control_char_still_fails(self):
        r"""대조군: 본문 이름이 다른 글자(`\^A`, 곧 `\u0001`)를 가리키면 그 테스트는 이 PR이 더한 것이 아니라 FAIL이다"""
        res, _ = self.feel_pr(FEEL_V20_IN_BODY.replace("(\\^@)", "(\\^A)"))
        self.assertTrue(lines(res, "FAIL", "verification"), res.lines)
        self.assertEqual(res.verdict(), "failure", res.lines)


class GitHubTextTest(unittest.TestCase):
    r"""github_text: 이름 안의 `\u00XX`(XX가 00~1f)를 GitHub가 본문·제목에서 바꿔 주는 꼴 `\^` + chr(0x40+XX)로 바꾼다.
    값은 PR #525 본문을 API로 고쳐 읽어 본 실험에서 왔다"""

    def test_control_escapes_become_caret_form(self):
        g = pr_check.github_text
        self.assertEqual(g("NUL(\\u0000)"), "NUL(\\^@)")
        self.assertEqual(g("SOH(\\u0001)"), "SOH(\\^A)")
        self.assertEqual(g("US(\\u001F)"), "US(\\^_)")
        self.assertEqual(g("US(\\u001f)"), "US(\\^_)")
        self.assertEqual(g(FEEL_V20), FEEL_V20_IN_BODY)

    def test_other_text_is_unchanged(self):
        r"""대조군: `\u007f`, 보통 글자, `\x`·`\n` 글, 보통 이름, 이미 `\^@`인 글은 그대로"""
        g = pr_check.github_text
        for text in ("DEL(\\u007f)", "A", "é", "\\x", "\\n", "내 책장 → 200", "NUL(\\^@)", FEEL_V20_IN_BODY):
            self.assertEqual(g(text), text, text)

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
