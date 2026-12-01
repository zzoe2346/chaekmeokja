#!/usr/bin/env python3
"""PR 하나를 머지해도 되는지 판정한다. CI(.github/workflows/pr-check.yml)가 main 쪽 이 파일로 돌린다.

PR 코드를 체크아웃하거나 실행하지 않는다. GitHub API로 PR 메타데이터, 바뀐 파일과 diff, 커밋,
다른 CI(server-ci·ios-ci·worker-ci)의 검사 결과와 JUnit 아티팩트만 읽는다.
그래서 PR이 이 파일이나 아래 목록을 고쳐도 그 PR의 판정은 바뀌지 않는다(고친 것 자체가 block이다).

쓰는 법:
    python3 -I scripts/pr_check.py --repo OWNER/NAME --pr N [--apply] [--merge]
    python3 -I scripts/pr_check.py --fixture FILE.json      # 시험용. API 대신 JSON을 읽는다

    --apply  block 항목에 걸리면 PR에 block 라벨을 붙이고, 판정을 커밋 상태(pr-check)로 남긴다
    --merge  판정이 통과면 squash 머지한다(초안, main이 아닌 기준은 하지 않는다).
             워크플로는 늘 붙인다. 저장소 변수 PR_CHECK_MERGE=false일 때만 빼서 멈춘다

출력: 줄마다 `FAIL|BLOCK|WAIT|NOTE|PASS <검사> <내용>`. 끝에 요약 한 줄.
종료 코드: 0 통과 / 1 실패 / 2 환경·입력 오류 / 3 다른 CI가 아직 끝나지 않음
판정 기준의 이유는 CONTRIBUTING.md "머지". block 경로 목록은 이 파일이 단일 출처다.
Python 3.9 표준 라이브러리와 gh만 쓴다.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

# -I로 돌려도 옆 파일을 읽게 한다
sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_names  # noqa: E402

BLOCK = "block"
APPROVED = "block-approved"
STATUS_CONTEXT = "pr-check"
# 이 검사 자신의 잡 이름. 다른 CI가 끝났는지 볼 때 뺀다
SELF_CHECK_NAMES = {"pr-check"}

# ── PR 제목 ─────────────────────────────────────────────────────────────────
TYPES = ("feat", "fix", "docs", "chore", "refactor", "test")
TITLE = re.compile(r'^(%s): \S.*?(?: \(SEO-\d+\))?$' % "|".join(TYPES))
# 끝 괄호에 SEO 번호가 아닌 옛 기능 ID(LIB-01, P-SES-02)를 쓴 것
OLD_ID_TAIL = re.compile(r'\((?!SEO-\d+\)$)[^)]*\b[A-Z]+-\d+[^)]*\)$')

# ── 경로 ───────────────────────────────────────────────────────────────────
MIGRATIONS = "server/src/main/resources/db/migration/"
SERVER_TEST_ROOT = "server/src/test/"
WORKER_TEST_ROOT = "worker/tests/"
IOS_TEST = re.compile(r'^ios/(ChaekmeokjaTests/|Packages/[^/]+/Tests/)')
IMPL = re.compile(r'^(server/src/main/|worker/src/|ios/(?!ChaekmeokjaTests/)(?!Packages/[^/]+/Tests/).*\.swift$)')


def is_test_path(p):
    return p.startswith(SERVER_TEST_ROOT) or p.startswith(WORKER_TEST_ROOT) or IOS_TEST.match(p) is not None


def is_impl_path(p):
    return IMPL.match(p) is not None


# ── block 항목 ────────────────────────────────────────────────────────────
# 넓게 잡는다. 위험하지 않은 변경에도 걸릴 수 있고, 그때 사람은 block-approved만 붙인다.
# (항목 이름, 경로 정규식). 경로로 정해지는 것만 여기. 스키마·API 계약·테스트 약화는 diff를 보는 함수가 따로 본다
SCORING_FILES = (
    "server/src/test/java/com/chaekmeokja/ArchitectureRulesTest.java",
    "server/src/test/java/com/chaekmeokja/ModularityTest.java",
    "server/src/test/java/com/chaekmeokja/TestcontainersConfiguration.java",
    "ios/.swift-format",
    "ios/Chaekmeokja.xctestplan",
    "worker/tests/conftest.py",
    "worker/tests/test_boundaries.py",
)
BLOCK_PATHS = [
    ("auth", r'^server/src/main/java/com/chaekmeokja/auth/'),
    ("auth", r'^ios/Packages/APIClient/Sources/APIClient/Auth/'),
    ("ios-signin", r'^ios/Chaekmeokja/Features/SignIn/'),
    ("ios-push", r'^ios/Chaekmeokja/Features/Push/'),
    ("ios-push", r'^ios/Chaekmeokja/App/AppDelegate\.swift$'),
    ("account-delete", r'^server/src/main/java/com/chaekmeokja/user/(.+/)?Account[^/]*\.java$'),
    ("dependency", r'^server/(build|settings)\.gradle\.kts$'),
    ("dependency", r'^server/gradle/'),
    ("dependency", r'^(server|worker)/Dockerfile$'),
    ("dependency", r'^worker/(pyproject\.toml|uv\.lock)$'),
    ("dependency", r'^ios/(.+/)?Package\.(swift|resolved)$'),
    ("dependency", r'^ops/'),
    ("privacy", r'^ios/.*PrivacyInfo\.xcprivacy$'),
    ("privacy", r'^ios/Config/Info\.plist$'),
    ("privacy", r'\.entitlements$'),
    ("privacy", r'^docs/legal/'),
    ("privacy", r'^site/'),
    ("checks", r'^\.github/'),
    ("checks", r'^\.claude/'),
    ("checks", r'^scripts/'),
    ("checks", r'^(%s)$' % "|".join(re.escape(p) for p in SCORING_FILES)),
]
BLOCK_PATHS = [(k, re.compile(p)) for k, p in BLOCK_PATHS]

# 새 마이그레이션 안의 문장 중 있던 데이터·모양을 바꾸는 것. 새 테이블·새 인덱스만 만드는 것은 걸리지 않는다
SCHEMA_DANGER = re.compile(
    r'\bDROP\s+(TABLE|COLUMN|INDEX|CONSTRAINT|SCHEMA|VIEW|TYPE|DEFAULT|NOT\s+NULL)\b|\bRENAME\b|\bTRUNCATE\b'
    r'|\bDELETE\s+FROM\b|(?<!ON )\bUPDATE\s+\w+|\bSET\s+NOT\s+NULL\b'
    r'|\bALTER\s+COLUMN\s+\S+\s+(SET\s+DATA\s+)?TYPE\b', re.I)

# 판정 줄로 보는 것. 머지된 테스트 파일에서 이런 줄을 지우거나 고치면 block. `Row(`는 Swift 테스트의 기대값 표 줄이다
JUDGMENT = re.compile(
    r'assert|expect|isEqualTo|isOk|isCreated|isNoContent|isNotFound|status\(|hasSize|contains|isEmpty|isTrue|isFalse'
    r'|jsonPath|\.value\(|@Test\b|@DisplayName|@ParameterizedTest|@RepeatedTest|advance\(|\.body\(|\.uri\('
    r'|#expect|#require|@Suite|\bRow\('
    r'|\braises\(|@pytest\.mark\.|\bdef test_')
# 더하기만으로 판정을 끄는 모양(Java·Swift·pytest). 머지된 테스트 파일에 더하면 block.
# 값 없는 return만 있는 줄은 Python·Swift에서 `;`가 없어 따로 본다(뒤에 주석이 붙어도)
NEUTRALIZE = re.compile(
    r'\bcatch\s*\(|@Disabled|\breturn\s*;|^\s*return\s*(#.*|//.*)?$|System\.exit|@ExtendWith|@RegisterExtension'
    r'|\.disabled\b|\.enabled\(\s*if:|\bwithKnownIssue\b'
    r'|\bpytest\.(mark\.)?(skip|skipif|xfail|importorskip)\b|\bexcept\b|\bsuppress\(|\bsys\.exit\(|\bos\._exit\(')

# openapi.yaml에서 지워도 계약이 깨지지 않는 줄(설명·예시)
OPENAPI_HARMLESS = re.compile(r'^\s*-?\s*(description|summary|example|examples|title)\s*:')

# (워크플로 파일, 아티팩트, 그 결과가 있어야 하는 경로)
JUNIT_SOURCES = [("server-ci.yml", "server-test-results", "server/"),
                 ("ios-ci.yml", "ios-junit", "ios/"),
                 ("worker-ci.yml", "worker-test-results", "worker/")]


class Result:
    def __init__(self, quiet=False):
        self.lines = []
        self.quiet = quiet

    def add(self, kind, check, msg):
        self.lines.append((kind, check, msg))
        if not self.quiet:
            print("%s %s %s" % (kind, check, msg), flush=True)

    def kinds(self, kind):
        return [l for l in self.lines if l[0] == kind]

    def verdict(self):
        if self.kinds("FAIL"):
            return "failure"
        if self.kinds("WAIT"):
            return "pending"
        return "success"


# ── 읽는 쪽: GitHub API 또는 시험용 JSON ─────────────────────────────────────

def gh(*args, check=True, input_text=None):
    p = subprocess.run(["gh"] + list(args), capture_output=True, text=True, input=input_text)
    if check and p.returncode != 0:
        raise RuntimeError("gh %s: %s" % (" ".join(args[:3]), p.stderr.strip()))
    return p.stdout


def gh_lines(path, jq):
    out = gh("api", "--paginate", path, "--jq", jq)
    return [json.loads(l) for l in out.splitlines() if l.strip()]


class GitHub:
    """GitHub API에서 읽는다. 쓰는 것(라벨·상태·머지)도 여기 있다"""

    def __init__(self, repo, number):
        self.repo, self.number = repo, number
        self._pr = None

    def pr(self):
        if self._pr is None:
            d = json.loads(gh("api", "repos/%s/pulls/%d" % (self.repo, self.number)))
            self._pr = {
                "number": d["number"], "title": d["title"], "body": d.get("body") or "", "draft": d["draft"],
                "state": d["state"], "labels": [l["name"] for l in d["labels"]],
                "head": {"sha": d["head"]["sha"], "ref": d["head"]["ref"]},
                "base": {"sha": d["base"]["sha"], "ref": d["base"]["ref"]},
            }
        return self._pr

    def files(self):
        """파일 목록과 patch. patch는 원문 diff에서 읽는다. JSON의 patch 값은 GitHub가 글자를 바꿔 준다
        (소스의 `\\\\u0000`이 `\\\\^@`로 와 테스트 이름이 JUnit 결과와 어긋났다, SEO-216).
        원문 diff를 받지 못하면(diff가 너무 큰 PR 등) JSON patch를 그대로 쓴다"""
        files = gh_lines("repos/%s/pulls/%d/files?per_page=100" % (self.repo, self.number),
                         "map({filename, status, patch, previous_filename})[]")
        try:
            diff = gh("api", "repos/%s/pulls/%d" % (self.repo, self.number), "-H", "Accept: application/vnd.github.diff")
        except RuntimeError:
            return files
        raw = diff_patches(diff)
        for f in files:
            if f["filename"] in raw:
                f["patch"] = raw[f["filename"]]
        return files

    def commits(self):
        out = []
        for c in gh_lines("repos/%s/pulls/%d/commits?per_page=100" % (self.repo, self.number),
                          "map({sha, message: .commit.message, parents: (.parents | length)})[]"):
            files = [] if c["parents"] > 1 else gh_lines(
                "repos/%s/commits/%s" % (self.repo, c["sha"]), ".files | map({filename, status})[]")
            out.append({"sha": c["sha"], "subject": c["message"].splitlines()[0], "parents": c["parents"],
                        "files": files})
        return out

    def base_migrations(self):
        p = subprocess.run(["gh", "api", "repos/%s/contents/%s?ref=%s" % (self.repo, MIGRATIONS.rstrip("/"),
                                                                       self.pr()["base"]["sha"]),
                            "--jq", ".[].name"], capture_output=True, text=True)
        return p.stdout.split() if p.returncode == 0 else []

    def checks(self):
        """이 PR head 커밋에서 돈 워크플로마다 가장 최근 실행의 잡들. 앞 실행이 취소되고 다시 돈 경우(본문 고침 등)
        취소된 잡을 실패로 세지 않게, 잡 이름이 아니라 워크플로 실행 단위로 최근 것을 고른다"""
        sha = self.pr()["head"]["sha"]
        runs = gh_lines("repos/%s/actions/runs?head_sha=%s&per_page=100" % (self.repo, sha),
                        ".workflow_runs | map({id, path, name, status, conclusion})[]")
        latest = {}
        for r in sorted(runs, key=lambda r: r["id"]):
            if not r["path"].endswith("/pr-check.yml"):
                latest[r["path"]] = r
        out = []
        for r in latest.values():
            if r["status"] != "completed":
                out.append({"name": r["name"], "status": r["status"], "conclusion": None})
                continue
            out += gh_lines("repos/%s/actions/runs/%d/jobs?per_page=100" % (self.repo, r["id"]),
                            ".jobs | map({name: \"%s / \\(.name)\", status, conclusion})[]" % r["name"])
        return [c for c in out if c["name"] not in SELF_CHECK_NAMES]

    def junit_dir(self, needed_prefixes):
        """다른 CI의 JUnit 아티팩트를 받는다. 이 PR head 커밋의 실행만 쓴다"""
        sha = self.pr()["head"]["sha"]
        runs = gh_lines("repos/%s/actions/runs?head_sha=%s&per_page=100" % (self.repo, sha),
                        ".workflow_runs | map({id, path, status})[]")
        d = Path(tempfile.mkdtemp(prefix="pr-check-junit-"))
        missing = []
        for workflow, artifact, prefix in JUNIT_SOURCES:
            mine = sorted([r for r in runs if r["path"].endswith("/" + workflow)], key=lambda r: r["id"])
            if not mine:
                if prefix in needed_prefixes:
                    missing.append("%s 실행이 없다" % workflow)
                continue
            p = subprocess.run(["gh", "run", "download", str(mine[-1]["id"]), "-R", self.repo, "-n", artifact,
                                "-D", str(d / artifact)], capture_output=True, text=True)
            if p.returncode != 0 and prefix in needed_prefixes:
                missing.append("%s 결과(%s)를 받지 못했다" % (workflow, artifact))
        return d, missing

    def add_label(self, name):
        gh("api", "-X", "POST", "repos/%s/issues/%d/labels" % (self.repo, self.number), "-f", "labels[]=%s" % name)

    def set_status(self, state, description, url):
        args = ["api", "-X", "POST", "repos/%s/statuses/%s" % (self.repo, self.pr()["head"]["sha"]),
                "-f", "state=%s" % state, "-f", "context=%s" % STATUS_CONTEXT,
                "-f", "description=%s" % description[:139]]
        if url:
            args += ["-f", "target_url=%s" % url]
        gh(*args)

    def merge(self):
        pr = self.pr()
        gh("api", "-X", "PUT", "repos/%s/pulls/%d/merge" % (self.repo, self.number), "-f", "merge_method=squash",
           "-f", "sha=%s" % pr["head"]["sha"], "-f", "commit_title=%s (#%d)" % (pr["title"], pr["number"]))


class Fixture:
    """시험용. JSON 하나에 pr·files·commits·base_migrations·checks·junit(사례 목록)을 담는다"""

    def __init__(self, data):
        self.data = data
        self.labels_added, self.statuses, self.merged = [], [], False

    def pr(self):
        return self.data["pr"]

    def files(self):
        return self.data.get("files", [])

    def commits(self):
        return self.data.get("commits", [])

    def base_migrations(self):
        return self.data.get("base_migrations", [])

    def checks(self):
        return [c for c in self.data.get("checks", []) if c["name"] not in SELF_CHECK_NAMES]

    def junit_dir(self, needed_prefixes):
        d = Path(tempfile.mkdtemp(prefix="pr-check-fixture-"))
        root = ET.Element("testsuite")
        for cls, name, status in self.data.get("junit", []):
            tc = ET.SubElement(root, "testcase", classname=cls, name=name)
            if status == "failed":
                ET.SubElement(tc, "failure")
            elif status == "skipped":
                ET.SubElement(tc, "skipped")
        ET.ElementTree(root).write(str(d / "TEST-fixture.xml"), encoding="utf-8")
        missing = ["%s 결과가 없다" % p for p in self.data.get("junit_missing", []) if p in needed_prefixes]
        return d, missing

    def add_label(self, name):
        self.labels_added.append(name)

    def set_status(self, state, description, url):
        self.statuses.append((state, description))

    def merge(self):
        self.merged = True


# ── diff 도우미 ────────────────────────────────────────────────────────────

def patch_lines(patch):
    """unified diff 조각 → (지운 줄, 더한 줄, [(종류, 줄)]) 종류는 ' '·'-'·'+'"""
    removed, added, seq = [], [], []
    for line in (patch or "").splitlines():
        if line.startswith("@@") or line.startswith("\\"):
            seq.append(("@", line))
            continue
        kind, text = line[:1], line[1:]
        if kind == "-":
            removed.append(text)
        elif kind == "+":
            added.append(text)
        else:
            kind = " "
        seq.append((kind, text))
    return removed, added, seq


def diff_patches(diff):
    """원문 diff(git diff 모양) → {파일 경로: 첫 `@@` 줄부터의 patch}. 조각이 없는 파일(이름만 바꿈, 바이너리)과
    따옴표로 감싼 경로는 넣지 않는다(그 파일은 JSON patch를 쓴다)"""
    out, path, hunk = {}, None, None

    def flush():
        if path and hunk:
            out[path] = "\n".join(hunk)

    for line in diff.splitlines():
        if line.startswith("diff --git "):
            flush()
            path, hunk = None, None
        elif hunk is not None:
            hunk.append(line)
        elif line.startswith("@@"):
            hunk = [line]
        elif line.startswith("+++ b/"):
            path = line[6:]
        elif line.startswith("--- a/") and path is None:
            path = line[6:]
    flush()
    return out


def is_comment_or_blank(line, path=""):
    """주석이나 빈 줄. `#`는 Python·셸·YAML에서만 주석이다. Swift의 `#`로 시작하는 줄은 판정(`#expect`·`#require`)이나
    컴파일 조건(`#if`)이다(SEO-216)"""
    s = line.strip()
    if not s or s.startswith("//") or s.startswith("*") or s.startswith("/*"):
        return True
    return s.startswith("#") and not path.endswith(".swift")


def norm(line):
    return " ".join(line.split())


def multiset_missing(needed, have):
    pool = {}
    for l in have:
        pool[l] = pool.get(l, 0) + 1
    missing = []
    for l in needed:
        if pool.get(l, 0) > 0:
            pool[l] -= 1
        else:
            missing.append(l)
    return missing


def migration_version(path):
    m = re.match(r'(?:.*/)?V(\d+)__', path)
    return int(m.group(1)) if m else None


# ── 검사 ──────────────────────────────────────────────────────────────────

def check_title(res, title):
    if TITLE.match(title) and not OLD_ID_TAIL.search(title):
        res.add("PASS", "title", title)
    else:
        res.add("FAIL", "title", "PR 제목이 `종류: 무엇을 (SEO-번호)` 꼴이 아니다(종류 %s, 괄호 모듈 없음, 번호는 생략 가능): %s"
                % ("·".join(TYPES), title))


def block_paths(res, files):
    hits = []
    for f in files:
        for p in filter(None, [f["filename"], f.get("previous_filename")]):
            for kind, pat in BLOCK_PATHS:
                if pat.search(p):
                    hits.append((kind, p))
                    break
    seen = set()
    for kind, p in hits:
        if (kind, p) not in seen:
            seen.add((kind, p))
            res.add("BLOCK", kind, p)


def check_migrations(res, files, base_names):
    """있던 마이그레이션은 고치지 않는다. 새 번호는 main의 마지막보다 크다. 있던 것을 지우거나 바꾸는 문장은 block"""
    base_max = max([v for v in map(migration_version, base_names) if v is not None] or [0])
    new_versions = {}
    for f in files:
        p = f["filename"]
        if not p.startswith(MIGRATIONS) and not (f.get("previous_filename") or "").startswith(MIGRATIONS):
            continue
        if f["status"] != "added":
            res.add("FAIL", "migration", "있던 마이그레이션을 바꿨다(%s): %s. 새 번호 파일로 바꾼다" % (f["status"], p))
            continue
        v = migration_version(p)
        if v is None or not re.match(r'^V\d+__[a-z0-9_]+\.sql$', Path(p).name):
            res.add("FAIL", "migration", "마이그레이션 이름이 V<번호>__<설명>.sql 꼴이 아니다: %s" % p)
            continue
        if v <= base_max:
            res.add("FAIL", "migration", "번호가 main의 마지막(V%d)보다 크지 않다: %s (main을 받아 번호를 올린다)" % (base_max, p))
        if v in new_versions:
            res.add("FAIL", "migration", "같은 번호가 둘이다: %s, %s" % (new_versions[v], p))
        new_versions[v] = p
        if f.get("patch") is None:
            res.add("BLOCK", "schema-change", "%s: diff를 읽지 못했다(너무 큼)" % p)
            continue
        _, added, _ = patch_lines(f["patch"])
        code = "\n".join(l.split("--")[0] for l in added)
        m = SCHEMA_DANGER.search(code)
        if m:
            res.add("BLOCK", "schema-change", "%s: %s" % (p, " ".join(m.group(0).split()).upper()))


def check_openapi(res, files):
    """openapi.yaml에서 지우기·이름 바꾸기·타입 바꾸기(지운 줄로 보인다), required 더하기, 새 DELETE는 block"""
    for f in files:
        p = f["filename"]
        if Path(p).name != "openapi.yaml":
            continue
        if f["status"] == "removed":
            res.add("BLOCK", "api-contract", "%s 를 지웠다" % p)
            continue
        if f.get("patch") is None:
            if f["status"] != "added":
                res.add("BLOCK", "api-contract", "%s: diff를 읽지 못했다(너무 큼)" % p)
            continue
        removed, added, seq = patch_lines(f["patch"])
        gone = multiset_missing([norm(l) for l in removed if l.strip() and not OPENAPI_HARMLESS.match(l)],
                                [norm(l) for l in added])
        if gone:
            res.add("BLOCK", "api-contract", "%s: 지우거나 바꾼 줄 %d개(첫 줄: %s)" % (p, len(gone), gone[0][:80]))
        # required 목록에 더한 항목: 새 파일 순서(문맥 + 더한 줄)에서 바로 위의 목록 아닌 줄이 `required:`
        parent = None
        for kind, text in seq:
            if kind == "@":
                parent = None
            s = text.strip()
            if kind in ("@", "-") or not s:
                continue
            if not s.startswith("- "):
                parent = s
                if kind == "+" and s.startswith("required: ["):
                    res.add("BLOCK", "api-contract", "%s: required를 바꿨다: %s" % (p, s[:60]))
            elif kind == "+" and parent == "required:":
                res.add("BLOCK", "api-contract", "%s: required에 더했다: %s" % (p, s[2:][:60]))
        if any(re.match(r'^\s+delete:\s*$', l) for l in added):
            res.add("BLOCK", "account-delete", "%s: 새 DELETE 엔드포인트" % p)


def check_test_weakening(res, files):
    """머지된 테스트 파일의 판정 줄을 고치거나 지우면 block. 테스트 더하기는 자유다"""
    for f in files:
        p = f["filename"]
        if not is_test_path(p) or f["status"] == "added":
            continue
        if f["status"] == "removed":
            res.add("BLOCK", "test-weakening", "머지된 테스트 파일을 지웠다: %s" % p)
            continue
        if f.get("patch") is None:
            if f["status"] != "renamed":
                res.add("BLOCK", "test-weakening", "%s: diff를 읽지 못했다(너무 큼)" % p)
            continue
        removed, added, _ = patch_lines(f["patch"])
        lost = multiset_missing([norm(l) for l in removed if JUDGMENT.search(l) and not is_comment_or_blank(l, p)],
                                [norm(l) for l in added if not is_comment_or_blank(l, p)])
        if lost:
            res.add("BLOCK", "test-weakening", "%s: 판정 줄을 지우거나 고쳤다: %s" % (p, lost[0][:80]))
        bad = [l.strip() for l in added if NEUTRALIZE.search(l) and not is_comment_or_blank(l, p)]
        if bad:
            res.add("BLOCK", "test-weakening", "%s: 판정을 끌 수 있는 줄을 더했다: %s" % (p, bad[0][:80]))


def is_test_commit(subject):
    return subject.startswith("test:") or subject.startswith("test(")


def check_commit_order(res, commits):
    """테스트 커밋이 구현 커밋보다 먼저. 테스트 커밋은 테스트만, 그 밖의 커밋은 테스트를 건드리지 않는다.
    main을 받은 병합 커밋은 main의 변경을 담고 있어 보지 않는다"""
    own = [c for c in commits if c.get("parents", 1) <= 1]
    first_test = first_impl = None
    any_test = any_impl = False
    for i, c in enumerate(own):
        paths = [f["filename"] for f in c["files"]]
        short = c["sha"][:7]
        tests = [p for p in paths if is_test_path(p)]
        impls = [p for p in paths if is_impl_path(p)]
        any_test = any_test or bool(tests)
        any_impl = any_impl or bool(impls)
        if is_test_commit(c["subject"]):
            if first_test is None:
                first_test = i
            outside = [p for p in paths if not is_test_path(p)]
            if outside:
                res.add("FAIL", "commits", "%s 테스트 커밋이 테스트 밖 파일을 바꿨다: %s" % (short, ", ".join(outside[:3])))
            continue
        if impls and first_impl is None:
            first_impl = i
        if tests:
            res.add("FAIL", "commits", "%s 테스트 커밋(`test: …`)이 아닌 커밋이 테스트 파일을 바꿨다: %s. 테스트는 test 커밋으로 나눈다"
                    % (short, ", ".join(tests[:3])))
    if any_impl and any_test:
        if first_test is None:
            res.add("FAIL", "commits", "테스트를 바꿨는데 `test: …` 커밋이 없다")
        elif first_impl is not None and first_impl < first_test:
            res.add("FAIL", "commits", "구현 커밋(%s)이 첫 테스트 커밋(%s)보다 먼저다. 테스트 커밋을 앞에 둔다"
                    % (own[first_impl]["sha"][:7], own[first_test]["sha"][:7]))
        else:
            res.add("PASS", "commits", "테스트 커밋이 구현 커밋보다 먼저다")
    elif any_impl:
        res.add("NOTE", "commits", "구현을 바꿨는데 테스트를 바꾸지 않았다")


def verification_names(body):
    """PR 본문 `## Verification` 표의 `테스트` 칸에서 `백틱` 안의 테스트 이름들. 다른 칸의 백틱(경로·명령)은 보지 않는다.
    절이 없으면 None, 표에 `테스트` 칸이 없으면 "no-column". 반환: [(행 첫 칸, [이름])]"""
    body = re.sub(r'<!--.*?-->', '', body or "", flags=re.S)
    m = re.search(r'^## Verification\s*$(.*?)(?=^## |\Z)', body, flags=re.M | re.S)
    if not m:
        return None
    rows = [[c.strip() for c in l.strip().strip("|").split("|")]
            for l in m.group(1).splitlines() if l.strip().startswith("|")]
    if not rows or "테스트" not in rows[0]:
        return "no-column"
    col = rows[0].index("테스트")
    out = []
    for cells in rows[1:]:
        if all(re.fullmatch(r':?-+:?', c) for c in cells if c):
            continue
        cell = cells[col] if col < len(cells) else ""
        out.append((cells[0], re.findall(r'`([^`]+)`', cell)))
    return out


def added_test_names(files):
    """이 PR이 새로 만든 테스트 이름. 더한 줄의 @DisplayName·@Test("…")·@pytest.mark.display에서 읽고,
    지운 줄에도 같은 이름이 있으면(옮기거나 고친 것) 새것으로 치지 않는다"""
    added, removed = set(), set()
    for f in files:
        p = f["filename"]
        if not is_test_path(p):
            continue
        r, a, _ = patch_lines(f.get("patch"))
        added |= {n for n in map(lambda l: test_names.test_name(p, l), test_names.join_wrapped(a)) if n}
        removed |= {n for n in map(lambda l: test_names.test_name(p, l), test_names.join_wrapped(r)) if n}
    return added - removed


def read_junit(d):
    """{이름: 상태}. 같은 이름이 여럿이면 하나라도 실패면 실패다. 이름 끝의 ()는 뗀다(JUnit이 메서드 이름에 붙인다)"""
    cases = {}
    rank = {"passed": 0, "skipped": 1, "failed": 2}
    for f in Path(d).rglob("*.xml"):
        try:
            root = ET.parse(str(f)).getroot()
        except ET.ParseError:
            continue
        for tc in root.iter("testcase"):
            if tc.find("failure") is not None or tc.find("error") is not None:
                st = "failed"
            elif tc.find("skipped") is not None:
                st = "skipped"
            else:
                st = "passed"
            name = re.sub(r'\(\)$', '', tc.get("name") or "")
            if rank[st] >= rank.get(cases.get(name), -1):
                cases[name] = st
    return cases


_CONTROL_ESCAPE = re.compile(r'\\u00([01][0-9a-fA-F])')


def github_text(name):
    """이름을 GitHub가 PR 본문·제목에서 주는 꼴로 맞춘다. GitHub는 글자 `\\u0000`~`\\u001f`를 캐럿 표기
    `\\^@`~`\\^_`로 바꿔 준다(PR #525에서 확인). 원문 diff와 JUnit 결과에는 그대로 있어, 세 쪽을 이 꼴로 맞춰 비교한다"""
    return _CONTROL_ESCAPE.sub(lambda m: "\\^" + chr(0x40 + int(m.group(1), 16)), name)


def check_verification(res, body, files, source, ci_done):
    rows = verification_names(body)
    if rows is None:
        res.add("FAIL", "verification", "PR 본문에 `## Verification` 표가 없다(| Done when | 테스트 | 그 밖의 확인 |)")
        return
    if rows == "no-column":
        res.add("FAIL", "verification", "Verification 표 머리에 `테스트` 칸이 없다(| Done when | 테스트 | 그 밖의 확인 |)")
        return
    names = [(row, n) for row, ns in rows for n in ns]
    for row, ns in rows:
        if not ns:
            res.add("NOTE", "verification", "테스트 없이 확인한 줄(사람이 본다): %s" % row[:80])
    if not names:
        return
    names = [(row, github_text(n)) for row, n in names]
    new = {github_text(n) for n in added_test_names(files)}
    for row, n in names:
        if n not in new:
            res.add("FAIL", "verification", "이 PR이 새로 만든 테스트가 아니다(더한 @DisplayName·@Test(\"…\")·"
                    "@pytest.mark.display에 없다): %s" % n[:100])
    if not ci_done:
        res.add("WAIT", "verification", "다른 CI가 끝나면 테스트 결과를 본다")
        return
    needed = {pre for _, _, pre in JUNIT_SOURCES if any(f["filename"].startswith(pre) and is_test_path(f["filename"])
                                                        for f in files)}
    d, missing = source.junit_dir(needed)
    for m in missing:
        res.add("FAIL", "verification", m)
    cases = {github_text(k): v for k, v in read_junit(d).items()}
    passed = 0
    for row, n in names:
        st = cases.get(re.sub(r'\(\)$', '', n))
        if st is None:
            res.add("FAIL", "verification", "CI에서 실행되지 않았다: %s" % n[:100])
        elif st != "passed":
            res.add("FAIL", "verification", "CI에서 %s: %s" % (st, n[:100]))
        else:
            passed += 1
    res.add("PASS" if passed == len(names) else "NOTE", "verification",
            "표의 테스트 %d개 중 %d개가 CI에서 통과했다" % (len(names), passed))


def check_ci(res, checks):
    """다른 CI가 끝났는가(True), 실패한 것이 있으면 FAIL"""
    if not checks:
        res.add("WAIT", "ci", "다른 CI 검사가 아직 없다")
        return False
    running = [c["name"] for c in checks if c["status"] != "completed"]
    if running:
        res.add("WAIT", "ci", "아직 도는 검사: %s" % ", ".join(sorted(running)[:5]))
        return False
    cancelled = [c["name"] for c in checks if c["conclusion"] == "cancelled"]
    if cancelled:
        res.add("WAIT", "ci", "취소된 검사가 있다(새 실행을 기다린다. 없으면 다시 돌린다): %s" % ", ".join(sorted(cancelled)[:5]))
        return False
    bad = [c["name"] for c in checks if c["conclusion"] not in ("success", "skipped", "neutral")]
    if bad:
        res.add("FAIL", "ci", "초록이 아닌 검사: %s" % ", ".join(sorted(bad)[:5]))
    else:
        res.add("PASS", "ci", "다른 CI %d개가 초록이다" % len(checks))
    return True


def run_checks(source, res):
    """판정. block 라벨을 새로 붙여야 하면 True를 함께 돌려준다"""
    pr = source.pr()
    files = source.files()
    check_title(res, pr["title"])
    block_paths(res, files)
    check_migrations(res, files, source.base_migrations())
    check_openapi(res, files)
    check_test_weakening(res, files)
    check_commit_order(res, source.commits())
    ci_done = check_ci(res, source.checks())
    check_verification(res, pr["body"], files, source, ci_done)

    labels = set(pr["labels"])
    need_label = bool(res.kinds("BLOCK")) and BLOCK not in labels
    if BLOCK in labels or need_label:
        if APPROVED in labels:
            res.add("PASS", "block", "block 항목이 있고 사람이 %s를 붙였다" % APPROVED)
        else:
            res.add("FAIL", "block", "block 항목이 있다. 사람이 보고 %s 라벨을 붙여야 머지된다" % APPROVED)
    return need_label


def summary(res):
    fails = res.kinds("FAIL")
    if fails:
        return "실패 %d개: %s" % (len(fails), fails[0][2])
    if res.kinds("WAIT"):
        return "다른 CI를 기다린다"
    blocks = res.kinds("BLOCK")
    return "통과" + (" (block %d개, 승인됨)" % len(blocks) if blocks else "")


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--repo")
    ap.add_argument("--pr", type=int)
    ap.add_argument("--fixture")
    ap.add_argument("--apply", action="store_true")
    ap.add_argument("--merge", action="store_true")
    a = ap.parse_args(argv)
    try:
        if a.fixture:
            source = Fixture(json.loads(Path(a.fixture).read_text()))
        elif a.repo and a.pr:
            source = GitHub(a.repo, a.pr)
        else:
            ap.error("--repo와 --pr, 또는 --fixture")
        pr = source.pr()
        res = Result()
        need_label = run_checks(source, res)
        verdict = res.verdict()
        text = summary(res)
        print("== %s: %s" % (verdict, text))
        url = None
        if os.environ.get("GITHUB_RUN_ID"):
            url = "%s/%s/actions/runs/%s" % (os.environ.get("GITHUB_SERVER_URL", "https://github.com"),
                                             os.environ.get("GITHUB_REPOSITORY", a.repo), os.environ["GITHUB_RUN_ID"])
        if a.apply:
            if need_label:
                source.add_label(BLOCK)
            source.set_status(verdict, text, url)
        if a.merge and verdict == "success":
            if pr["draft"] or pr["base"]["ref"] != "main" or pr.get("state", "open") != "open":
                print("== 머지하지 않는다(초안, main이 아닌 기준, 옛 흐름, 닫힘 중 하나)")
            else:
                source.merge()
                print("== 머지했다")
    except (RuntimeError, KeyError, ValueError) as e:
        print("ERROR %s" % e, file=sys.stderr)
        return 2
    return {"success": 0, "failure": 1, "pending": 3}[verdict]


if __name__ == "__main__":
    sys.exit(main())
